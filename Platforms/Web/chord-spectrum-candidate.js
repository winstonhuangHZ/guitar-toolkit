// Independent frame classifier. Keep absolute pitch until partial rejection,
// as in GuitarTunerKit's ChordQualityEvidence. Never use the selected chord.
import { qualities } from './chords-data.js';

const patterns = Object.entries(qualities).map(([quality, [, , intervals]]) =>
  ({ quality, tones: intervals.map(i => i % 12) }));

// Precompute a zero-padded Hann transform. Only reflect frequencies below
// 1.1 kHz into pitch classes; higher partials supply no independent votes.
function makeSpectrum(length, stride) {
  const count = Math.floor(length / stride);
  const bits = Math.ceil(Math.log2(2 * count)), size = 2 ** bits;
  const re = new Float64Array(size), im = new Float64Array(size);
  const cos = new Float64Array(size / 2), sin = new Float64Array(size / 2);
  const win = new Float64Array(count), index = new Uint32Array(count);
  for (let i = 0; i < count; i++) {
    win[i] = (1 - Math.cos(2 * Math.PI * i / (count - 1))) / (2 * stride);
    let j = i;
    for (let bit = 0; bit < bits; bit++, j >>>= 1) index[i] = 2 * index[i] + (j & 1);
  }
  for (let i = 0; i < size / 2; i++) {
    cos[i] = Math.cos(-2 * Math.PI * i / size);
    sin[i] = Math.sin(-2 * Math.PI * i / size);
  }
  return samples => {
    re.fill(0); im.fill(0);
    const offset = samples.length - count * stride;
    for (let i = 0, j = offset; i < count; i++) {
      let sum = 0;
      for (let k = 0; k < stride; k++) sum += samples[j++];
      re[index[i]] = win[i] * sum;
    }
    for (let half = 1; half < size; half *= 2) {
      const step = size / (2 * half);
      for (let start = 0; start < size; start += 2 * half) {
        for (let i = start, t = 0; i < start + half; i++, t += step) {
          const j = i + half;
          const r = cos[t] * re[j] - sin[t] * im[j];
          const s = sin[t] * re[j] + cos[t] * im[j];
          re[j] = re[i] - r; im[j] = im[i] - s;
          re[i] += r; im[i] += s;
        }
      }
    }
    for (let i = 0; i < size / 2; i++) re[i] = Math.hypot(re[i], im[i]);
    return re;
  };
}

function classify(notes) {
  const chroma = new Float64Array(12);
  let bass = -1;
  for (const { pc, strength } of notes) {
    if (bass < 0 && strength >= 0.14) bass = pc;
    chroma[pc] = Math.max(chroma[pc], strength);
  }
  const total = chroma.reduce((a,b) => a + b, 0);
  let best = null, runner = 0;
  for (let root = 0; root < 12; root++) {
    if (chroma[root] < 0.09) continue;
    const minor = chroma[(root + 3) % 12], major = chroma[(root + 4) % 12];
    for (const { quality, tones } of patterns) {
      const power = quality === 'power';
      if (power && (bass !== root || Math.max(minor, major) > 0.065)) continue;
      if (Math.min(minor, major) > 0.5 * Math.max(minor, major) &&
          (tones.includes(3) || tones.includes(4))) continue;
      let weakest = 1, sum = 0;
      for (const interval of tones) {
        const strength = chroma[(root + interval) % 12];
        sum += strength;
        weakest = Math.min(weakest, strength);
      }
      // Add an extension only with positive evidence, not spectral leakage.
      if (weakest < (power ? 0.18 : tones.length > 3 ? 0.135 : 0.078)) continue;
      const coverage = sum / total;
      if (coverage < (power ? 0.94 : 0.82)) continue;
      const score = sum - 0.1 * tones.length + (bass === root ? 0.2 : 0);
      if (!best || score > best.score) {
        runner = best?.score ?? 0;
        best = { root, quality, score, weakest, coverage };
      } else runner = Math.max(runner, score);
    }
  }
  if (!best || best.score - runner < 0.025) return null;
  const {root, quality, coverage, weakest} = best;
  return {root, quality, confidence: Math.min(1, coverage * (0.55 + 0.7 * weakest))};
}

export function createDetector(sampleRate, a4 = 440) {
  const stride = Math.max(1, Math.floor(sampleRate / 10000));
  const rate = sampleRate / stride;
  let length = 0, transform;
  return samples => {
    if (!Number.isFinite(sampleRate) || sampleRate < 8000 || !(a4 > 0) ||
        samples.length < sampleRate * 0.08) return null;
    const limit = Math.min(samples.length, Math.ceil(sampleRate * 0.24));
    if (limit !== length) {
      length = limit;
      transform = makeSpectrum(length, stride);
    }
    const mag = transform(samples), hz = rate / mag.length;
    const first = Math.ceil(55 / hz), last = Math.floor(1100 / hz);
    let max = 0, energy = 0;
    for (let i = first; i <= last; i++) {
      max = Math.max(max, mag[i]); energy += mag[i] ** 2;
    }
    // Reject near silence and diffuse noise before normalising.
    if (!(max > 0.0002 * length / stride) || max ** 2 < energy * 0.022) return null;
    const peaks = [];
    for (let i = first; i <= last; i++) {
      if (mag[i] < 0.052 * max || mag[i] <= mag[i-1] || mag[i] < mag[i+1]) continue;
      const left = Math.log(mag[i-1] / mag[i]), right = Math.log(mag[i+1] / mag[i]);
      const frequency = hz * (i + 0.5 * (left - right) / (left + right));
      const pitch = 69 + 12 * Math.log2(frequency / a4);
      const midi = Math.round(pitch);
      if (Math.abs(midi - pitch) > 0.4) continue;
      peaks.push({ frequency, pc: midi % 12, strength: mag[i] / max });
    }
    if (peaks.length < 2 || peaks.length > 22) return null;
    const sources = [];
    for (const peak of peaks) {
      const partial = sources.some(parent => {
        const n = Math.round(peak.frequency / parent.frequency);
        return n >= 2 && Math.abs(peak.frequency - n * parent.frequency) <
          Math.max(1.2, peak.frequency * 0.013) && parent.strength >= 0.35 * peak.strength;
      });
      if (!partial) sources.push(peak);
    }
    if (sources.length < 2) return null;
    // If the first observed peak is harmonic 2, a 3:2 pair alone
    // is ambiguous. Look beyond the chroma band for harmonic 5, which
    // should NOT be strong in a clean root + fifth dyad.
    const base = sources[0].frequency / 2;
    if (base >= 52 && sources.every(p => {
      const ratio = p.frequency / base;
      return Math.abs(ratio - Math.round(ratio)) < 0.026;
    }) && sources.some(p => Math.abs(p.frequency / base - 3) < 0.026)) {
      const probe = Math.round(base * 5 / hz);
      if (sources.length > 2 || Math.max(mag[probe-1], mag[probe], mag[probe+1]) > max * .08)
        return null;
    }
    return classify(sources);
  };
}
