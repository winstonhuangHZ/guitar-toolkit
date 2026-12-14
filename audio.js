// Shared browser audio primitives. No recording, uploads, or third-party services.
const names = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'];
export const midiHz = (midi, reference = 440) => reference * 2 ** ((midi - 69) / 12);
export const noteName = midi => names[(midi % 12 + 12) % 12] + (Math.floor(midi / 12) - 1);
export const cents = (hz, targetHz) => 1200 * Math.log2(hz / targetHz);

export function rms(samples) {
  let power = 0;
  for (const x of samples) power += x * x;
  return Math.sqrt(power / samples.length);
}

// Normalised square-difference pitch estimator for a single sustained note.
// Decimate for the search, then refine the peak at the device sample rate.
// A sustained periodic signal has positive peaks at each full period. The
// earliest near-maximal one avoids choosing arbitrarily long subharmonics.
export function detectPitch(samples, sampleRate) {
  if (!samples?.length || !Number.isFinite(sampleRate) || sampleRate < 6000) return null;
  const stride = Math.max(1, Math.floor(sampleRate / 12000));
  const rate = sampleRate / stride;
  const size = Math.min(Math.floor(samples.length / stride), Math.floor(rate * .125));
  const start = samples.length - size * stride;
  const maxLag = Math.min(Math.ceil(rate / 26), Math.floor(size * .43));
  const minLag = Math.floor(rate / 1450);
  if (maxLag <= minLag + 2) return null;
  const signal = new Float32Array(size);
  let mean = 0;
  for (let i = 0, offset = start; i < size; i++) {
    let sum = 0;
    for (let k = 0; k < stride; k++) sum += samples[offset++];
    signal[i] = sum / stride;
    mean += signal[i];
  }
  mean /= size;
  let power = 0;
  for (let i = 0; i < size; i++) {
    signal[i] -= mean;
    power += signal[i] * signal[i];
  }
  if (!(power / size > 0.000002)) return null;
  const scores = new Float64Array(maxLag + 2);
  let best = 0;
  for (let lag = minLag - 1; lag <= maxLag + 1; lag++) {
    let dot = 0, sum = 0;
    for (let i = lag; i < size; i++) {
      const a = signal[i], b = signal[i - lag];
      dot += a * b;
      sum += a * a + b * b;
    }
    scores[lag] = 2 * dot / sum;
    if (lag > minLag && scores[lag - 1] > scores[lag - 2] && scores[lag - 1] >= scores[lag]) {
      best = Math.max(best, scores[lag - 1]);
    }
  }
  if (best < .67) return null;
  let peak = minLag;
  while (peak <= maxLag && !(scores[peak] >= best * .95 &&
    scores[peak] > scores[peak - 1] && scores[peak] >= scores[peak + 1])) peak++;
  if (peak > maxLag) return null;
  const similarity = lag => {
    let sum = 0, dot = 0;
    for (let i = start + lag; i < samples.length; i++) {
      const a = samples[i] - mean, b = samples[i - lag] - mean;
      sum += a * a + b * b;
      dot += a * b;
    }
    return 2 * dot / sum;
  };
  let lag = peak * stride;
  let score = similarity(lag);
  for (let i = (peak - 1) * stride; i <= (peak + 1) * stride; i++) {
    const s = similarity(i);
    if (s > score) { lag = i; score = s; }
  }
  const a = similarity(lag - 1), c = similarity(lag + 1);
  const shape = 2 * score - a - c;
  const offset = shape > 0 ? Math.max(-.5, Math.min(.5, (c - a) / (2 * shape))) : 0;
  const hz = sampleRate / (lag + offset);
  return hz >= 26 && hz <= 1450 && score >= .52 ? hz : null;
}

// The returned disposer is available *before* the permission dialog resolves.
// Even streams granted after navigation or cancellation are immediately closed.
export function startMicrophone({ onFrame, onReady = () => {}, onError = () => {}, fftSize = 8192 }) {
  let context, stream, source, analyser, frame;
  let closed = false, last = -Infinity;
  function stop() {
    if (closed) return;
    closed = true;
    if (frame != null) cancelAnimationFrame(frame);
    source?.disconnect();
    analyser?.disconnect();
    stream?.getTracks().forEach(track => track.stop());
    if (context && context.state !== 'closed') context.close().catch(() => {});
  }
  function fail(error) {
    if (closed) return;
    stop();
    onError(error);
  }
  async function begin() {
    if (!navigator.mediaDevices?.getUserMedia || !window.isSecureContext) {
      throw new Error('Microphone access requires HTTPS or localhost in a supported browser.');
    }
    const Context = window.AudioContext || window.webkitAudioContext;
    if (!Context) throw new Error('This browser does not support Web Audio.');
    context = new Context();
    // Initiate resume and capture within the same user gesture, before awaiting.
    const resumed = context.resume().catch(fail);
    const granted = await navigator.mediaDevices.getUserMedia({
      audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false, channelCount: 1 }
    });
    if (closed) { granted.getTracks().forEach(track => track.stop()); return; }
    stream = granted;
    await resumed;
    if (closed) return;
    const track = stream.getAudioTracks()[0];
    if (!track || track.readyState === 'ended') throw new Error('The audio input disconnected.');
    track.addEventListener('ended', () => fail(new Error('The audio input disconnected.')), { once: true });
    source = context.createMediaStreamSource(stream);
    analyser = context.createAnalyser();
    analyser.fftSize = fftSize;
    source.connect(analyser); // Never monitor the microphone back through the speakers.
    const samples = new Float32Array(fftSize);
    function tick(now) {
      if (closed) return;
      if (now - last >= 45) {
        last = now;
        try {
          analyser.getFloatTimeDomainData(samples);
          onFrame(samples, context.sampleRate, analyser);
        } catch (error) { fail(error); return; }
      }
      if (!closed) frame = requestAnimationFrame(tick);
    }
    onReady();
    if (!closed) frame = requestAnimationFrame(tick);
  }
  begin().catch(fail);
  return stop;
}
