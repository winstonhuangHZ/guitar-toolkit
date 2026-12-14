// Frame-local chord estimate. No microphone state, reference chord or history.
import { qualities } from './chords-data.js';

const templates = Object.entries(qualities).map(([quality, [, , steps]]) =>
  ({ quality, intervals: steps.map(step => step % 12) }));

// Reuse FFT storage and twiddles across analyser callbacks.
function spectrumPlan(n) {
  const real = new Float64Array(n), imag = new Float64Array(n);
  const cos = new Float64Array(n/2), sin = new Float64Array(n/2);
  const reverse = new Uint32Array(n), magnitude = new Float64Array(n/2);
  for (let i = 0; i < n; i++) {
    reverse[i] = (reverse[i >> 1] >> 1) | ((i & 1) ? n/2 : 0);
    if (i < n/2) {
      cos[i] = Math.cos(2 * Math.PI * i / n);
      sin[i] = -Math.sin(2 * Math.PI * i / n);
    }
  }
  return (samples, start, length, stride) => {
    real.fill(0);
    imag.fill(0);
    for (let i = 0; i < length; i++) {
      let x = 0;
      for (let j = 0; j < stride; j++) x += samples[start + stride*i + j];
      real[reverse[i]] = x * (0.5 - 0.5 * Math.cos(2 * Math.PI * i / length)) / stride;
    }
    for (let half = 1; half < n; half *= 2) {
      const step = n/(2*half);
      for (let i = 0; i < n; i += 2*half) {
        for (let j = i, k = 0; j < i+half; j++, k += step) {
          const q = j+half;
          const a = real[q]*cos[k] - imag[q]*sin[k];
          const b = real[q]*sin[k] + imag[q]*cos[k];
          real[q] = real[j]-a; imag[q] = imag[j]-b;
          real[j] += a; imag[j] += b;
        }
      }
    }
    for (let i = 0; i < n/2; i++) magnitude[i] = Math.sqrt(real[i]**2 + imag[i]**2);
    return magnitude;
  };
}

const first = 35, last = 84;
const partials = Array.from({length: 8}, (_, i) => ({
  offset: Math.round(12*Math.log2(i+1)), weight: 1/(i+1)**0.85,
}));
const norm = partials.reduce((sum, p) => sum + p.weight*p.weight, 0);

// Fit positive, sparse weights for harmonic stacks. Subtracting the fitted
// upper partials before octave folding keeps a single pluck from implying V.
function separate(peaks, notes, chroma) {
  notes.fill(0);
  chroma.fill(0);
  const residual = peaks.slice();
  for (let sweep = 0; sweep < 5; sweep++) {
    for (let m = first; m <= last; m++) {
      if (peaks[m] < 0.05) continue;
      let dot = 0;
      for (const p of partials) dot += residual[m+p.offset]*p.weight;
      const next = Math.max(0, notes[m] + (dot-0.04)/norm);
      const delta = next-notes[m];
      for (const p of partials) residual[m+p.offset] -= delta*p.weight;
      notes[m] = next;
    }
  }
  let bass = -1;
  for (let m = first; m <= last; m++) {
    let strength = Math.min(notes[m], peaks[m]);
    // A loud third partial can exceed the average guitar envelope. It
    // cannot establish a fifth by itself. Look for a lower independent tone.
    for (const p of partials) {
      if (!p.offset || p.offset % 12 === 0 || m-p.offset < first) continue;
      if (notes[m-p.offset] > 0.22 && peaks[m] <= 1.2*peaks[m-p.offset]) {
        strength = 0;
        break;
      }
    }
    if (strength < 0.065) continue;
    if (bass < 0 && strength > 0.15) bass = m%12;
    chroma[m%12] += strength;
  }
  return bass;
}

function classify(chroma, bass) {
  let total = 0, max = 0;
  for (let i = 0; i < 12; i++) {
    chroma[i] = Math.sqrt(chroma[i]);
    total += chroma[i];
    max = Math.max(max, chroma[i]);
  }
  if (!max) return null;
  let best = -Infinity, runner = -Infinity, result = null;
  for (let root = 0; root < 12; root++) {
    if (chroma[root] < 0.27*max) continue;
    for (const {quality, intervals} of templates) {
      let support = 0, min = max;
      for (const interval of intervals) {
        const value = chroma[(root+interval)%12];
        support += value;
        min = Math.min(min, value);
      }
      const power = quality === 'power';
      if (min < (power ? 0.37 : 0.23)*max || support/total < (power ? 0.83 : 0.72)) continue;
      const score = support/total + (bass === root ? 0.095 : 0)
        + 0.05*chroma[root]/max - 0.068*intervals.length;
      if (score > best) {
        runner = best;
        best = score;
        result = {root, quality, confidence: Math.min(1, support/total)};
      } else runner = Math.max(runner, score);
    }
  }
  if (!result || best-runner < 0.013) return null;
  result.confidence *= 0.55 + 0.45*Math.min(1, (best-runner)/0.15);
  return result;
}

export function createDetector(sampleRate) {
  if (!Number.isFinite(sampleRate) || sampleRate < 8000) throw new RangeError('Invalid sample rate');
  const stride = Math.max(1, Math.floor(sampleRate/10000));
  const bins = 8192, width = sampleRate/(stride*bins);
  const transform = spectrumPlan(bins);
  const peaks = new Float64Array(128), notes = new Float64Array(last+1);
  const chroma = new Float64Array(12);
  return samples => {
    const length = Math.min(Math.floor(samples.length/stride), Math.floor(0.235*sampleRate/stride));
    if (length*stride/sampleRate < 0.075) return null;
    const mag = transform(samples, samples.length-length*stride, length, stride);
    const lo = Math.ceil(58/width), hi = Math.floor(3600/width);
    let max = 0, sum = 0;
    for (let k = lo; k <= hi; k++) {
      max = Math.max(max, mag[k]);
      sum += mag[k];
    }
    if (!(max/length > 0.00015 && max*(hi-lo) > 7*sum)) return null;
    peaks.fill(0);
    for (let k = lo; k <= hi; k++) {
      const a = mag[k-1], b = mag[k], c = mag[k+1];
      if (b < 0.04*max || b <= a || b < c) continue;
      const hz = width*(k + 0.5*(a-c)/(a-2*b+c));
      const m = Math.round(69+12*Math.log2(hz/440));
      peaks[m] = Math.max(peaks[m], b/max);
    }
    const bass = separate(peaks, notes, chroma);
    return classify(chroma, bass);
  };
}
