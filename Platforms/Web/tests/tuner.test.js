import {PRESETS, matchPitch} from '../tuner.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import {detectPitch, cents, noteName, midiHz, startMicrophone} from '../audio.js';

function waveform(hz, sampleRate, amplitudes = [1], noise = 0) {
  let seed = 808;
  return Float32Array.from({ length: 8192 }, (_, i) => {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
    const t = i / sampleRate;
    return .3 * Math.exp(-t * 3) * amplitudes.reduce(
      (s, amp, k) => s + amp * Math.sin(2 * Math.PI * hz * (k + 1) * t + .1 * k), 0
    ) + noise * (seed / 2 ** 31 - 1);
  });
}

test('Chromatic names, reference tuning and signed cent offsets', () => {
  assert.equal(noteName(40), 'E2');
  assert.equal(noteName(42), 'F♯2');
  assert.equal(midiHz(69, 432), 432);
  assert.equal(cents(220,440), -1200);
});

test('Standard, Drop D, DADGAD, B0 bass, capo and detuned plucks', () => {
  for (const sr of [44100, 48000, 96000]) {
    for (const midi of [23, 38, 40, 45, 50, 55, 57, 59, 62, 64, 66, 76, 88]) {
      for (const delta of [-25, -7, 0, .5, 7, 25]) {
        const f = midiHz(midi) * 2 ** (delta / 1200);
        const estimate = detectPitch(waveform(f, sr, [1, .38, .19, .05]), sr);
        assert.ok(estimate && Math.abs(cents(estimate, f)) < 2, [sr, midi, delta, f, estimate].join(' '));
      }
    }
  }
});

test('Weak low E, genuine upper octave and low E in noise', () => {
  for (const [midi, harmonics, noise] of [[40,[.15, 1, .25],0], [52,[1,.21],0], [40,[1,.25,.3],.02]]) {
    const f = midiHz(midi);
    const hz = detectPitch(waveform(f, 48000, harmonics, noise), 48000);
    assert.ok(hz && Math.abs(cents(hz,f)) < 3, String(hz));
  }
});

test('Reject silence, DC offset, white noise and bad sample rates', () => {
  for (const input of [new Float32Array(8192), new Float32Array(8192).fill(.04), waveform(0,48000,[],.4)]) {
    assert.equal(detectPitch(input,48000),null);
  }
  assert.equal(detectPitch([1,1],NaN),null);
});

test('Stop during pending permission disposes the late stream', async () => {
  const old = Object.getOwnPropertyDescriptor(globalThis, 'window');
  const oldMedia = Object.getOwnPropertyDescriptor(globalThis, 'navigator');
  let accept, closed = 0, stopped = 0, ready = false;
  const result = new Promise(resolve => { accept = resolve; });
  try {
    globalThis.window = {isSecureContext:true,AudioContext:class {
      async resume() {}
      async close() { closed++; }
    }};
    Object.defineProperty(globalThis, 'navigator', {configurable:true,value:{mediaDevices:{getUserMedia:() => result}}});
    const stop = startMicrophone({onReady: () => { ready = true; }});
    stop(); stop();
    accept({getTracks:() => [{stop:() => stopped++}]});
    await result;
    await Promise.resolve();
    assert.equal(closed,1);
    assert.equal(stopped,1);
    assert.equal(ready,false);
  } finally {
    if (oldMedia) Object.defineProperty(globalThis,'navigator',oldMedia); else delete globalThis.navigator;
    if (old) Object.defineProperty(globalThis,'window',old); else delete globalThis.window;
  }
});

test('Auto, locked, re-entrant, chromatic and capo targets remain distinct', () => {
  const notes = PRESETS.find(p => p.id === 'guitar-standard').notes.map(n => n + 2);
  assert.equal(matchPitch(midiHz(66),notes,null,440).index,5);
  assert.equal(matchPitch(midiHz(66),notes,0,440).distant,true);
  const uke = PRESETS.find(p => p.id === 'ukulele-c').notes;
  assert.equal(matchPitch(midiHz(60),uke,null,440).index,1);
  assert.equal(matchPitch(432,[],null,432).delta,0);
  assert.equal(new Set(PRESETS.map(p => p.id)).size,PRESETS.length);
});
