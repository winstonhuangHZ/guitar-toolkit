import { test } from 'node:test';
import assert from 'node:assert/strict';
import { millimetres, octaveError, reliefCheck, saddleAdvice, setupKey } from '../setup.js';

test('Relief warnings use physical measurements, not display units', () => {
  assert.equal(reliefCheck(), 'missing');
  assert.equal(reliefCheck({ text: '0', unit: 'mm' }), 'zero');
  assert.equal(reliefCheck({ text: '0,25', unit: 'mm' }), 'compare');
  assert.equal(reliefCheck({ text: '1', unit: 'mm' }), 'large');
  assert.equal(reliefCheck({ text: '2', unit: 'mm' }), 'large');
  assert.equal(reliefCheck({ text: '2', unit: 'inch' }), 'compare');
  assert.equal(reliefCheck({ text: '5.04', unit: 'inch' }), 'large');
  assert.equal(millimetres('bass', { text: '4', unit: 'inch' }), 1.5875);
  for (const text of ['-1', '0', '20.5', '3mm', '0x8', '1e2', 'abc', '']) {
    assert.equal(millimetres('treble', { text, unit: 'mm' }), null);
  }
});

test('Shared saddles need both readings, no direction for conflicting pairs', () => {
  for (const n of [6,4,2]) {
    const pair = { [n]: '+4' };
    assert.equal(saddleAdvice('shared', pair, n), 'incomplete');
    pair[n-1] = '−3';
    assert.equal(saddleAdvice('shared', pair, n-1), 'compromise');
    pair[n-1] = '2';
    assert.equal(saddleAdvice('shared', pair, n), 'compromise');
    pair[n-1] = '5';
    assert.equal(saddleAdvice('shared', pair, n), 'lengthen');
  }
  assert.equal(saddleAdvice('tom', {1:'-4'}, 1), 'shorten');
  assert.equal(saddleAdvice('individual', {2:'-2'}, 2), 'close');
  assert.equal(saddleAdvice('fixed', {5:'9'}, 5), 'observe');
  assert.equal(saddleAdvice('individual', {1:'101'}, 1), 'incomplete');
});

test('Octave comparison uses measured open pitch', () => {
  assert.equal(octaveError(110.8, 221.6), 0);
  for (const delta of [-5.5, 4.2]) {
    assert.ok(Math.abs(octaveError(110.8, 221.6 * 2 ** (delta/1200)) - delta) < 1e-6);
  }
  for (const invalid of [0, 110.8, NaN, 880]) assert.equal(octaveError(110.8, invalid), null);
});

test('Baselines do not cross profiles, bridges, tunings or references', () => {
  const notes = [40, 45, 50, 55, 59, 64];
  const keys = [
    setupKey(1, 'fixed', notes, 440), setupKey(2, 'fixed', notes, 440),
    setupKey(1, 'tom', notes, 440), setupKey(1, 'fixed', notes, 442),
    setupKey(1, 'fixed', [38, ...notes.slice(1)], 440)
  ];
  assert.equal(new Set(keys).size, 5);
});
