import {test} from 'node:test';
import assert from 'node:assert/strict';
import {library} from '../chords.js';

test('native-derived chord diagrams contain every listed pitch class, with no extra tones',()=>{
  assert.equal(library.length,190);
  assert.equal(library.reduce((n,item)=>n+item.shapes.length,0),525);
  for(const {required,shapes} of library){
    for(const {notes,frets,fingers} of shapes){
      assert.equal(notes.length,6);
      assert.equal(fingers.length,6);
      assert.deepEqual(new Set(notes.filter(n=>n!==null).map(n=>n%12)),new Set(required));
      assert.deepEqual(notes,frets.map((f,i)=>f===-1?null:[40,45,50,55,59,64][i]+f));
    }
  }
});
test('C major open voicing keeps muted low E and its doubled notes',()=>{
  const c=library.find(c=>c.name==='C');
  assert.deepEqual(c.shapes[0].notes,[null,48,52,55,60,64]);
  assert.equal(library.find(c=>c.aliases.includes('dbm7')).name,'C♯m7');
});
import {shapeTracker} from '../chords.js';
import {midiHz} from '../audio.js';
test('shape check skips mutes, rejects wrong pitch and held unison, stops after last pluck',()=>{
  const track=shapeTracker([null,48,48,55,null,64],442);
  const play=n=>Array.from({length:4},()=>track(midiHz(n,442))).at(-1);
  assert.equal(play(60).string,5);
  assert.equal(play(48).string,4);
  assert.equal(play(48).string,4);
  track(null);
  assert.equal(play(48).string,3);
  track(null);
  assert.equal(play(55).string,1);
  track(null);
  assert.equal(play(64),null);
});
