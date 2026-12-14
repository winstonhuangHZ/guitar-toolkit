import test from 'node:test';
import assert from 'node:assert/strict';
import { createDetector } from '../chord-template-candidate.js';

function strum(notes, rate, cents = 0) {
  const frame = new Float32Array(8192);
  notes.forEach((note, i) => {
    const f = 440*2**((note-69+cents/100)/12);
    for (let k = Math.floor(i*rate*0.008); k < frame.length; k++) {
      const t = k/rate - 0.008*i;
      for (let h = 1; h <= 8; h++) {
        frame[k] += 0.075*Math.sin(2*Math.PI*h*f*t+i)*Math.exp(-1.2*h*t)/h;
      }
    }
  });
  return frame;
}

for (const rate of [44100, 48000]) {
  test('guitar voicings at '+rate, () => {
    const detect = createDetector(rate);
    for (const [notes, root, quality] of [
      [[40,47,52,56,59,64],4,'major'],
      [[45,52,57,60,64],9,'minor'],
      [[50,57,62,66],2,'major'],
      [[48,52,55,60,64],0,'major'],
      [[43,50,55,59,62,67],7,'major'],
      [[40,47,52],4,'power'],
      [[45,52,55,61,64],9,'dominantSeventh'],
    ]) {
      for (const detune of [-10,0,10]) {
        const result = detect(strum(notes,rate,detune));
        assert.equal(result?.root,root,notes+' '+detune+' '+JSON.stringify(result));
        assert.equal(result.quality,quality);
        assert.ok(result.confidence > 0 && result.confidence <= 1);
      }
    }
  });
  test('abstain on isolated notes, silence, noise and short data at '+rate, () => {
    const detect = createDetector(rate);
    for (let m=40; m<=76; m++) assert.equal(detect(strum([m],rate)),null);
    assert.equal(detect(new Float32Array(8192)),null);
    assert.equal(detect(new Float32Array(512)),null);
    let seed = 123;
    const noise = Float32Array.from({length:8192}, () => (seed = seed*16807%2147483647)/2147483647-0.5);
    assert.equal(detect(noise),null);
  });
}
