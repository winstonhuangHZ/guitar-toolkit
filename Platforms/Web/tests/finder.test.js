import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createTracker } from '../chord-finder.js';

const C={root:0,quality:'major',confidence:0.8};
const Am={root:9,quality:'minor',confidence:0.85};
function replay(votes) {
  const track=createTracker();
  return votes.map((v,i)=>track(v,.05,i*50)?.key??null);
}
test('reject isolated outliers and follow two-frame switches',()=>{
  assert.deepEqual(replay([C,C,Am,C,Am,Am,null,null]),
    [null,'0:major','0:major','0:major','0:major','9:minor','9:minor',null]);
});
test('silence and delayed callbacks drop stale results immediately',()=>{
  const track=createTracker();
  assert.equal(track(C,.03,0),null);
  assert.equal(track(C,.03,50).root,0);
  assert.equal(track(C,0,100),null);
  assert.equal(track(C,.03,150),null);
  assert.equal(track(C,.03,200).root,0);
  assert.equal(track(C,.03,500),null);
});
test('unstable, invalid or non-positive votes never acquire',()=>{
  for(const vote of [null,{...C,confidence:0},{...C,quality:'constructor'},{...C,root:12}])
    assert.deepEqual(replay([C,Am,C,vote,vote]),Array(5).fill(null));
});
