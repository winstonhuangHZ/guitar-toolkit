import test from 'node:test';
import assert from 'node:assert/strict';
import { createDetector } from '../chord-spectrum-candidate.js';

function strum(notes, rate = 48000, levels = [], harmonics = [1, .52, .39, .23, .16, .08]) {
  const x = new Float32Array(8192);
  notes.forEach((n, j) => {
    const angle = 2 * Math.PI * 440 * 2 ** ((n - 69) / 12) / rate;
    for (let i = 0; i < x.length; i++) {
      const k = i - Math.round(rate * j * .007);
      if (k < 0) continue;
      const env = .06 * (levels[j] ?? 1) * Math.exp(-3 * k / rate);
      for (let h = 0; h < harmonics.length; h++)
        x[i] += env * harmonics[h] * Math.sin((h + 1) * angle * k + .4 * h);
    }
  });
  return x;
}

test('spectrum: guitar voicings including doubled notes and quiet thirds', () => {
  for (const rate of [44100, 48000]) {
    const detect = createDetector(rate);
    for (const [notes, root, quality, levels] of [
      [[48,52,55,60,64],0,'major'],
      [[40,47,52,55,59,64],4,'minor'],
      [[40,47,52,56,59,64],4,'major',[1,1,1,.24]],
      [[45,52,57,60,64],9,'minor'],
      [[50,57,62,66],2,'major'],
      [[43,50,55],7,'power'],
      [[45,52,55,61,64],9,'dominantSeventh']
    ]) {
      const result = detect(strum(notes, rate, levels));
      assert.equal(result?.root, root, String(notes));
      assert.equal(result.quality, quality, String(notes));
      assert.ok(result.confidence > 0 && result.confidence <= 1);
    }
  }
});

test('spectrum: no names for single strings, noise, silence or clashing thirds', () => {
  const detect = createDetector(48000);
  const noise = new Float32Array(8192);
  assert.equal(detect(noise), null);
  let rng = 32;
  for (let i = 0; i < noise.length; i++) {
    rng = (Math.imul(1664525, rng) + 1013904223) >>> 0;
    noise[i] = rng / 2 ** 32 - .5;
  }
  assert.equal(detect(noise), null);
  assert.equal(detect(strum([45,52,60,61])), null);
  for (let n = 38; n < 80; n++) {
    assert.equal(detect(strum([n])), null);
    assert.equal(detect(strum([n], 48000, [], [.01,1,.85,.51,.42,.28])), null, String(n));
  }
});
