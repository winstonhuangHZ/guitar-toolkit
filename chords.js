import { mountFinder } from "./chord-finder.js";
import { startMicrophone, detectPitch, midiHz, cents } from './audio.js';
import { rows, qualities } from './chords-data.js';

const names = 'C C♯ D D♯ E F F♯ G G♯ A A♯ B'.split(' ');
const flat = 'C Db D Eb E F Gb G Ab A Bb B'.split(' ');
const tuning = [40,45,50,55,59,64];
const pitch = n => names[n % 12] + (Math.floor(n/12)-1);
const fold = s => s.toLowerCase().replaceAll('♯','#').replaceAll('♭','b').replace(/\s/g,'');

// Keep only complete voicings here: diagrams and the interval legend must agree.
export const library = [];
for (const row of rows.split('\n')) {
  const [r,key,shape,fingering] = row.split('|');
  const root = +r;
  const [suffix,quality,intervals] = qualities[key];
  const frets = shape.split(',').map(Number);
  const fingers = fingering.split(',').map(Number);
  const notes = frets.map((f,i)=> f<0 ? null : tuning[i]+f);
  const classes = new Set(notes.filter(n=>n!==null).map(n=>n%12));
  const required = intervals.map(n=>(n+root)%12);
  if (classes.size !== required.length || required.some(n=>!classes.has(n))) continue;
  let item = library.find(c=>c.root===root && c.key===key);
  if (!item) {
    item = {root,key,quality,required,name:names[root]+suffix,shapes:[],
      aliases:[names[root],flat[root]].flatMap(n=>[n+suffix,n+quality]).map(fold)};
    library.push(item);
  }
  item.shapes.push({frets,fingers,notes});
}

function diagram({frets,fingers,notes},showFingers) {
  const low = Math.max(...frets)<=5 ? 1 : Math.min(...frets.filter(n=>n>0));
  const count = Math.max(5,Math.max(...frets)-low+1);
  const x = i=>34+36*i, y=f=>34+32*f;
  const lines = Array.from({length:count+1},(_,i)=>
    '<path d="M34 '+y(i)+'h180" stroke="currentColor" opacity="'+(i===0&&low===1?'0.95':'0.28')+'" stroke-width="'+(i===0&&low===1?4:1)+'"/>').join('');
  const strings = frets.map((f,i)=>`<path d="M${x(i)} 34V${y(count)}" stroke="currentColor" opacity=".48" stroke-width="${2-.22*i}"/>`).join('');
  const marks = frets.map((f,i)=>{
    const cy = y(f-low+.5);
    return f<=0?`<text x="${x(i)}" y="22">${f===0?'○':'×'}</text>`:
      `<circle cx="${x(i)}" cy="${cy}" r="13" fill="currentColor"/><text x="${x(i)}" y="${cy+4}" class="cc-dot">${showFingers ? fingers[i]||'' :names[notes[i]%12]}</text>`;
  }).join('');
  return `<svg class="cc-diagram" role="img" aria-label="Frets from string six to one: ${frets.map(f=>f<0?'muted':f).join(', ')}" viewBox="0 0 248 ${y(count)+8}"><text x="14" y="55" font-size="13">${low}</text>${lines}${strings}${marks}</svg>`;
}

// Damped harmonic pluck. Double notes come from separate strings, not pitch classes.
function pluck(ctx,midi,t,ref) {
  const frequency = ref * 2 ** ((midi-69)/12);
  const gain=ctx.createGain();
  gain.connect(ctx.destination);
  gain.gain.setValueAtTime(0,t);
  gain.gain.linearRampToValueAtTime(.105,t+.006);
  gain.gain.exponentialRampToValueAtTime(.036,t+.23);
  gain.gain.exponentialRampToValueAtTime(.0001,t+2.7);
  const osc=ctx.createOscillator();
  osc.frequency.value=frequency;
  osc.setPeriodicWave(ctx.createPeriodicWave(new Float32Array(9),new Float32Array([0,1,.49,.36,.12,.03,.09,.08,.03])));
  osc.connect(gain); osc.start(t); osc.stop(t+2.8);
  osc.onended=()=>{osc.disconnect();gain.disconnect()};
}

function reference(){
  try {
    const a4=JSON.parse(localStorage.getItem('gt.tuner.v1'))?.reference;
    if(Number.isFinite(a4)&&a4>=400&&a4<=480) return a4;
  } catch {}
  return 440;
}

// Monophonic exercise, not a polyphonic chord classifier. Require a release
// between notes so that sustaining a note cannot complete a doubled unison.
export function shapeTracker(notes, a4=440){
  const order=notes.map((midi,i)=>({midi,string:6-i})).filter(n=>n.midi!==null);
  let current=0, stable=0, release=false;
  return hz=>{
    const target=order[current];
    if(!target) return null;
    if(!hz) release=false;
    const correct=hz&&Math.abs(cents(hz,midiHz(target.midi,a4)))<=35;
    stable=correct&&!release ? stable+1:0;
    if(stable>=3){ current++; stable=0; release=true; }
    return order[current]||null;
  };
}

function mountLibrary(container) {
  let chosen = library.find(c=>c.name==='C'), index=0, fingers=true, ctx, disposed=false;
  const root=document.createElement('div');
  root.className='cc';
  container.replaceChildren(root);
  const $=s=>root.querySelector(s);
  root.innerHTML=`<header><h1>Chord library</h1><p>Standard tuning · E2 A2 D3 G3 B3 E4</p></header>
    <div class="cc-search"><input type="search" placeholder="Search chords, e.g. Am7" aria-label="Search chords"><select id="cc-root" aria-label="Filter by root"><option value="">All roots</option>${names.map((n,i)=>`<option value="${i}">${n}</option>`).join('')}</select><select id="cc-quality" aria-label="Filter by quality"><option value="">All qualities</option>${Object.entries(qualities).map(([k,[,q]])=>`<option value="${k}">${q}</option>`).join('')}</select></div>
    <div class="cc-choices" role="group" aria-label="Chord results"></div>
    <div class="cc-layout"><section class="panel cc-card"></section><div class="cc-side">
      <section class="panel cc-notes"></section>
      <section class="panel"><div class="cc-between"><h2 class="eyebrow">Fretboard</h2><select aria-label="Fret range" id="cc-range"><option value="0">Open – 5</option><option value="5">5 – 10</option><option value="10">10 – 15</option><option value="15">15 – 20</option></select></div><div class="cc-neck"></div>
      <p>Tap a fret to hear it. Rings mark the root; filled notes show the rest of the chord.</p></section>
    </div></div><div class="cc-status" role="status"></div>`;
  const range=$('#cc-range');
  function choices(){
    const term=fold($('input').value), quality=$('#cc-quality').value, selectedRoot=$('#cc-root').value;
    const matches=library.filter(c=>(selectedRoot===''||c.root===+selectedRoot)&&(!quality||quality===c.key)&&c.aliases.some(a=>a.includes(term)));
    if (term) {
      matches.sort((a,b)=>Number(b.aliases.includes(term))-Number(a.aliases.includes(term)));
    } else if (!selectedRoot && !quality) {
      // Put common open chords first; detailed variants remain searchable.
      const common=['C','Am','G','D','Em','A','E','Dm','F','B7','G7','A7'];
      const rank=c=>common.includes(c.name)?common.indexOf(c.name):common.length;
      matches.sort((a,b)=>rank(a)-rank(b));
    }
    $('.cc-choices').innerHTML=matches.map((c,i)=>`<button tabindex="${(matches.includes(chosen)?c===chosen:i===0)?0:-1}" data-choice="${library.indexOf(c)}" aria-pressed="${c===chosen}">${c.name}</button>`).join('')||'<p>No matching chords. Try another name or quality.</p>';
  }
  function neck(){
    const frets=Array.from({length:6},(_,i)=>i+Number(range.value));
    $('.cc-neck').innerHTML='<span></span>'+frets.map(f=>`<span>${f}</span>`).join('')+
      [...tuning].reverse().map((open,j)=>`<span>${j===0?'e':names[open%12]}</span>`+
        frets.map(f=>{
          const n=open+f;
          return `<button aria-label="String ${j+1}, fret ${f}, ${pitch(n)}" data-note="${n}" class="${n%12===chosen.root?'cc-root':chosen.required.includes(n%12)?'cc-tone':''}">${names[n%12]}</button>`;
        }).join('')).join('');
  }
  let stopMic;
  function highlight(string){
    root.querySelectorAll('.cc-row button').forEach((b,i)=>b.classList.toggle('cc-current',6-i===string));
  }
  function stopCheck(message=''){
    highlight(null);
    stopMic?.();stopMic=null;
    if($('.cc-check')){
      $('.cc-check').textContent='Check shape';
      $('.cc-progress').textContent=message;
    }
  }
  function check(){
    if(stopMic) return stopCheck();
    ctx?.close().catch(()=>{}); ctx=null;
    const track=shapeTracker(chosen.shapes[index].notes,reference());
    const hint=$('.cc-progress');
    const show=target=>{
      if(!target) return stopCheck('Shape complete. All pitches matched.');
      const msg='Pluck string '+target.string+' · '+pitch(target.midi);
      if(hint.textContent!==msg){hint.textContent=msg;highlight(target.string)}
    };
    hint.textContent='Waiting for microphone…';
    $('.cc-check').textContent='Stop';
    stopMic=startMicrophone({
      onReady:()=>show(track(null)),
      onFrame:(samples,rate)=>show(track(detectPitch(samples,rate))),
      onError:e=>stopCheck(e.name==='NotAllowedError'?'Microphone blocked. Allow access in browser settings.':e.message)
    });
  }
  function render(){
    stopCheck();
    const shape=chosen.shapes[index];
    $('.cc-card').innerHTML=`<div class="cc-between"><strong aria-live="polite">${chosen.name}</strong><button class="button-primary" data-action="play"><svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><path fill="currentColor" d="M2 1.3v9.4L11 6Z"/></svg> Strum</button></div>
      <p>${chosen.quality}</p>
      ${diagram(shape,fingers)}
      <div class="cc-between"><button data-action="prev" ${index===0?'disabled':''}>Previous</button><span>Shape ${index+1} of ${chosen.shapes.length}</span><button data-action="next" ${index+1===chosen.shapes.length?'disabled':''}>Next</button></div>
      <label><input type="checkbox" ${fingers?'checked':''}> Show finger numbers</label>
      <p>1 index · 2 middle · 3 ring · 4 little<br>○ open · × muted</p>`;
    $('.cc-notes').innerHTML=`<h2 class="eyebrow">Notes in this shape</h2><div class="cc-row">${shape.notes.map((n,i)=>`<button ${n===null?'disabled':'data-note="'+n+'"'}><small>${6-i}</small>${n===null?'×':pitch(n)}</button>`).join('')}</div><p>Tap a note to hear it. To check your shape, pluck one string at a time, muting it before the next. The mic checks pitch, not string identity.</p><div class="cc-between cc-check-row"><button class="cc-check" data-action="check">Check shape</button><span class="cc-progress" role="status"></span></div>`;
    neck();
  }
  function play(notes){
    try{
      ctx ??= new (window.AudioContext||window.webkitAudioContext)();
      const audio=ctx;
      const ref=reference();
      audio.resume().then(()=>{
        if(disposed || audio!==ctx)return;
        const start=audio.currentTime+.01;
        notes.filter(n=>n!==null).forEach((n,i)=>pluck(audio,n,start+i*.037,ref));
        $('.cc-status').textContent='';
      }).catch(audioError);
    } catch {audioError()}
  }
  function audioError(){if(!disposed) $('.cc-status').textContent='Playback unavailable. Check audio permissions.'}
  root.addEventListener('click',e=>{
    const b=e.target.closest('button');if(!b)return;
    const {note,choice,action}=b.dataset;
    if(action==='check')return check();
    stopCheck();
    if(note) return play([+note]);
    if(action==='play')return play(chosen.shapes[index].notes);
    if(choice!=null){
      chosen=library[+choice];index=0;
      root.querySelectorAll('[data-choice]').forEach(el=>{el.tabIndex=el===b?0:-1;el.setAttribute('aria-pressed',el===b)});
      render();
    }else if(action==='prev'||action==='next'){
      index+=action==='prev'?-1:1;render();
      $(`[data-action="${action}"]`).focus({preventScroll:true});
    }
  });
  $('.cc-choices').addEventListener('keydown',e=>{
    const b=e.target;
    const next={ArrowRight:b.nextElementSibling,ArrowLeft:b.previousElementSibling,
      Home:b.parentElement.firstElementChild,End:b.parentElement.lastElementChild}[e.key];
    if(next?.tagName==='BUTTON'){
      e.preventDefault();next.click();next.focus();
    }
  });
  $('input').addEventListener('input',()=>{choices();$('.cc-choices').scrollLeft=0});
  $('input').addEventListener('keydown',e=>{if(e.key==='Enter')$('.cc-choices button')?.click()});
  for(const filter of [$('#cc-root'),$('#cc-quality')]) {
    filter.addEventListener('change',()=>{
      choices();$('.cc-choices').scrollLeft=0;
      const first=$('.cc-choices button');
      if(first && !$('.cc-choices [aria-pressed=true]')) first.click();
    });
  }
  range.addEventListener('change',neck);
  root.addEventListener('change',e=>{
    if(e.target.type==='checkbox'){
      fingers=e.target.checked;
      $('.cc-diagram').outerHTML=diagram(chosen.shapes[index],fingers);
    }
  });
  choices();render();
  function suspend(){stopCheck();ctx?.close().catch(()=>{});ctx=null}
  return {suspend, dispose(){disposed=true;suspend();root.remove()}};
}

export function mount(container) {
  const shell=document.createElement('div');
  shell.className='cc';
  shell.innerHTML=`<div class="cc-modes" role="group" aria-label="Chord tools">
    <button aria-pressed="true">Library</button><button aria-pressed="false">Find Chord</button>
    </div><div class="cc-library"></div><div class="cc-finder" hidden></div>`;
  container.replaceChildren(shell);
  const [bar, catalogue, finder]=shell.children;
  const libraryView=mountLibrary(catalogue);
  let closeFinder;
  for(const button of bar.children) button.onclick=()=>{
    if(button.getAttribute('aria-pressed')==='true')return;
    const finding=button===bar.lastElementChild;
    if(finding) {
      libraryView.suspend();
      closeFinder=mountFinder(finder,names);
    } else {
      closeFinder?.();closeFinder=null;
    }
    catalogue.hidden=finding;
    finder.hidden=!finding;
    for(const b of bar.children)b.setAttribute('aria-pressed',String(b===button));
  };
  return ()=>{closeFinder?.();libraryView.dispose();shell.remove()};
}
