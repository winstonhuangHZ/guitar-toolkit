import test from 'node:test';
import assert from 'node:assert/strict';
import {patterns, tapTempo, huntPositions, attackQuestion, pitchPair, nextLevel} from '../practice.js';

test('all 19 native metres include the correct group accents', () => {
  assert.equal(patterns.length,19);
  assert.deepEqual(patterns.filter(p=>p.label==='7/8').map(p=>p.starts), [[0,2,4],[0,3,5],[0,2,5]]);
  for (const {beats,starts} of patterns) {
    assert.equal(starts[0],0);
    assert.ok(starts.every((n,i)=>n<beats && (i===0 || n>starts[i-1])));
  }
});

test('tap tempo filters bounces, resets after a break and clamps to 30–260', () => {
  const taps=[];
  assert.equal(tapTempo(taps,100),null);
  assert.equal(tapTempo(taps,125),null);
  assert.equal(tapTempo(taps,600),120);
  assert.equal(tapTempo(taps,3400),null);
  assert.equal(tapTempo(taps,3600),260);
  assert.equal(tapTempo(taps,8000),null);
  assert.equal(tapTempo(taps,10200),30);
});

test('hunt keeps physical positions distinct and applies tuning, capo and fret limits', () => {
  const strings=[40,45,50,55,59,64];
  assert.deepEqual([...huntPositions(strings,0,[0,5],9)], ['1:5','3:2','5:0','6:5']);
  assert.deepEqual([...huntPositions([40,40],1,[0,5],9)], ['1:4','2:4']);
  assert.deepEqual([...huntPositions([38,45,50,55,59,64],0,[5,8],9)], ['1:5','4:7','6:7']);
  assert.equal(huntPositions([40],0,[0,0],9).size,0);
});

test('every open chord has four distinct choices including its answer', () => {
  for (const name of ['C','G','D','A','E','Am','Em','Dm']) {
    const {shape,choices}=attackQuestion(name);
    assert.equal(shape.length,6);
    assert.equal(new Set(choices).size,4);
    assert.ok(choices.includes(name));
  }
  assert.equal(attackQuestion('Am').shape,'x02210');
});

test('adaptive pitch advances after two correct answers; skip is neutral', () => {
  assert.deepEqual(nextLevel(0,0,true),[0,1]);
  assert.deepEqual(nextLevel(0,1,true),[1,0]);
  assert.deepEqual(nextLevel(1,1,null),[1,1]);
  assert.deepEqual(nextLevel(2,1,false),[1,0]);
  assert.deepEqual(nextLevel(0,1,false),[0,0]);
  assert.deepEqual(nextLevel(4,1,true),[4,0]);
  for (const amount of [50,35,20,10,5]) for (const up of [false,true]) {
    const [a,b]=pitchPair(69,amount,up);
    assert.equal(a,440);
    assert.ok(Math.abs(1200*Math.log2(b/a)-(up?amount:-amount))<1e-9);
  }
});
