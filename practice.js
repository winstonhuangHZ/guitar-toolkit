import { PRESETS, tunerPreferences } from './tuner.js';
// Browser practice desk. Timed games count only active time; audio uses the Web Audio clock.
const standard = [40, 45, 50, 55, 59, 64];
const names = ['C','C♯','D','D♯','E','F','F♯','G','G♯','A','A♯','B'];
const frets = [[0,5], [5,12], [0,12], [12,17]];
const offsets = [50,35,20,10,5];
const shuffled = values => {
  const bag = [...values];
  for (let i = bag.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [bag[i], bag[j]] = [bag[j], bag[i]];
  }
  return bag;
};
const clampTempo = n => Math.max(30, Math.min(260, Math.round(n)));

// Same denominator-beat convention and groupings as MetronomePattern.swift.
export const patterns = [
  [4,[2]], [4,[3]], [4,[4]], [4,[3,2]], [4,[3,3]], [4,[4,3]], [8,[3]],
  [8,[3,2]], [8,[2,3]], [8,[3,3]], [8,[2,2,3]], [8,[3,2,2]], [8,[2,3,2]],
  [8,[3,3,3]], [8,[2,2,2,3]], [8,[3,3,2,2]], [8,[2,3,2,3]], [8,[3,3,3,2]], [8,[3,3,3,3]]
].map(([unit, groups]) => {
  const beats = groups.reduce((a,b) => a+b, 0);
  const starts = groups.map((_,i) => groups.slice(0,i).reduce((a,b) => a+b, 0));
  return {beats, unit, groups, starts, label: beats+'/'+unit};
});

export function tapTempo(taps, now) {
  if (now - taps.at(-1) > 2500) taps.length = 0;
  if (now - taps.at(-1) < 150) return null;
  taps.push(now);
  if (taps.length > 6) taps.shift();
  return taps.length > 1 ? clampTempo(60000 * (taps.length-1) / (now - taps[0])) : null;
}

export function huntPositions(notes, capo, bounds, target) {
  const matches = new Set();
  notes.slice().reverse().forEach((midi, row) => {
    for (let fret = bounds[0]; fret <= bounds[1]; fret++) {
      if ((midi + capo + fret) % 12 === target) matches.add((row+1)+':'+fret);
    }
  });
  return matches;
}

export function nextLevel(level, streak, answer) {
  if (answer === null) return [level, streak];
  if (!answer) return [Math.max(0,level-1),0];
  return streak ? [Math.min(offsets.length-1,level+1),0] : [level,1];
}

export function pitchPair(midi, cents, higher) {
  const first = 440 * 2 ** ((midi - 69)/12);
  return [first, first * 2 ** ((higher ? cents : -cents)/1200)];
}

function load(key) {
  try { return JSON.parse(localStorage.getItem(key)) || {}; } catch { return {}; }
}
function save(key, value) {
  try { localStorage.setItem(key, JSON.stringify(value)); } catch { /* Private session */ }
}

// A practice instrument owns its context. Closing it also cancels sounds already
// scheduled in the look-ahead window, including a not-yet-played second tone.
function sound() {
  let context;
  return {
    async start() {
      const Audio = window.AudioContext || window.webkitAudioContext;
      const ctx = context ||= new Audio();
      if (ctx.state !== 'running') await ctx.resume();
      return ctx === context && ctx.state === 'running' ? ctx : null;
    },
    stop() {
      const old = context;
      context = null;
      if (old && old.state !== 'closed') old.close().catch(() => {});
    }
  };
}

function tone(ctx, hz, when, volume, length, click = false) {
  const osc = ctx.createOscillator(), gain = ctx.createGain();
  osc.type = click ? 'triangle' : 'sine';
  osc.frequency.value = hz;
  gain.gain.setValueAtTime(0, when);
  gain.gain.linearRampToValueAtTime(volume, when + (click ? .002 : .018));
  if (click) gain.gain.exponentialRampToValueAtTime(.00001, when+length);
  else {
    gain.gain.setValueAtTime(volume, when+length-.03);
    gain.gain.linearRampToValueAtTime(0, when+length);
  }
  osc.connect(gain).connect(ctx.destination);
  osc.start(when);
  osc.stop(when + length);
  return osc;
}

const dictionary = {
  Practice:'练习', Metronome:'节拍器', 'Fretboard Hunt':'指板寻音', 'Pitch Challenge':'音高挑战',
  'Chord Time Attack':'和弦竞速', 'Time signature':'拍号', 'Tap tempo':'点击测速',
  'Beat grouping':'节拍分组', 'Tempo':'速度', 'Increase tempo':'加速', 'Decrease tempo':'减速',
  'Playback options':'播放选项', 'Volume':'音量', 'Accent group starts':'重音提示', 'Stopped':'已停止',
  'Start':'开始', 'Stop':'停止', 'Starting…':'启动中…', 'Tap again':'再次点击', 'Beat':'拍', 'Bar':'小节',
  'Quarter notes':'四分音符', 'Eighth notes':'八分音符', 'per bar':'每小节', 's':'秒',
  'Audio unavailable. Check your browser’s sound settings.':'无法播放，请检查浏览器声音设置。',
  'Find every':'找出所有', 'Found':'已找到', 'Mistakes':'错误', 'Hint':'提示', 'Skip':'跳过',
  'Next note':'下一音', 'Complete!':'已完成！', 'Already found':'已找到此音', 'Try again':'请再试一次',
  'Correct':'正确', 'Incorrect':'不正确', 'Hint used':'已使用提示', 'Frets':'品位', 'Capo':'变调夹',
  'Left-handed':'左手模式', 'Standard E':'标准调弦', 'Custom':'自定义', 'String':'弦', 'Fret':'品',
  'Question':'题目', 'Score':'得分', 'Streak':'连对', 'Time left':'剩余时间', 'Pause':'暂停',
  'Paused':'已暂停', 'Resume':'继续', 'End round':'结束本轮', 'Play again':'再玩一次',
  'What chord is this?':'这是什么和弦？', 'Open chords':'开放和弦', 'Duration':'时长',
  'Identify the shape. Each correct answer scores 10 points.':'看指法猜和弦，每答对一次得 10 分。',
  'Standard E · no capo':'标准调弦 · 无变调夹', 'Best score':'最高分', 'Best streak':'最长连对',
  'Skipped':'已跳过', 'Replays':'重播', 'Pitch difference':'音高差', 'Adaptive':'自适应',
  'Is B higher or lower?':'B 音更高还是更低？', 'Play A → B':'播放 A → B', 'Replay A → B':'重播 A → B',
  'B was higher':'B 音更高', 'B was lower':'B 音更低', 'Higher':'更高', 'Lower':'更低',
  'Listening…':'播放中…', 'Last round':'上一轮', 'Pairs':'组', '20 pairs':'20 组',
  'Two correct answers narrow the gap. A miss widens it.':'连续答对两次缩小音高差，答错则扩大。',
  'Round complete':'本轮结束', 'Muted':'不弹', 'Open':'空弦', 'Play':'播放',
  'Choose the second tone’s direction.':'判断第二个音是更高还是更低。', 'No answers':'未作答'
};
const button = (id, label, cls = 'button-secondary') =>
  `<button type="button" class="${cls}" data-pr="${id}">${label}</button>`;
const primary = (id, label) => button(id, label, 'button-primary');
const metric = (label, id, value, cls='') =>
  `<div class="pr-metric ${cls}"><span class="eyebrow">${label}</span><strong data-score="${id}">${value}</strong></div>`;
const join = a => a.join('');
const audioError = 'Audio unavailable. Check your browser’s sound settings.';

export function mount(container) {
  if (!document.querySelector('link[data-practice-css]')) {
    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.dataset.practiceCss = '';
    link.href = new URL('./practice.css', import.meta.url).href;
    document.head.append(link);
  }
  const t = key => document.documentElement.lang.startsWith('zh') ? dictionary[key] || key : key;
  const tools = [
    ['Metronome', metronome], ['Fretboard Hunt', hunt],
    ['Chord Time Attack', attack], ['Pitch Challenge', pitch]
  ];
  container.innerHTML = `<section class="gt-practice">
    <h1>${t('Practice')}</h1>
    <div class="pr-tabs" role="group" aria-label="${t('Practice')}">${join(tools.map(([name],i) =>
      `<button type="button" aria-pressed="false" data-mode="${i}">${t(name)}</button>`))}</div>
    <div class="pr-tool"></div></section>`;
  const root = container.querySelector('.gt-practice'), tabs = root.querySelector('.pr-tabs');
  const stage = root.querySelector('.pr-tool');
  let dispose, current = -1;
  function open(i) {
    if (i === current) return;
    dispose?.();
    current = i;
    for (const b of tabs.children) b.setAttribute('aria-pressed', String(+b.dataset.mode === i));
    stage.replaceChildren();
    dispose = tools[i][1](stage,t);
  }
  tabs.onclick = e => { const b = e.target.closest('[data-mode]'); if (b) open(+b.dataset.mode); };
  open(0);
  return () => { dispose?.(); tabs.onclick = null; root.remove(); };
}

function metronome(el,t) {
  const key = 'gt.practice.metro.v1', prior = load(key), taps = [], player = sound();
  const state = {
    tempo: Number.isFinite(prior.tempo) ? clampTempo(prior.tempo) : 90,
    index: Number.isInteger(prior.index) && patterns[prior.index] ? prior.index : 2,
    volume: Number.isFinite(prior.volume) ? Math.min(100,Math.max(0,prior.volume)) : 60,
    accent: prior.accent !== false
  };
  el.innerHTML = `<div class="pr-columns">
    <div class="pr-column">
      <section class="panel pr-centre">
        <div class="pr-pulses" aria-hidden="true"></div>
        <div class="pr-bpm"><strong>${state.tempo}</strong> <span>BPM</span></div>
        <div class="pr-beat muted"></div>
        ${primary('start',t('Start'))}
        <div class="pr-error" role="status"></div>
      </section>
      <section class="panel pr-controls">
        <div class="pr-row"><h2>${t('Tempo')}</h2>
          <div class="pr-flow">${button('tap',t('Tap tempo'))}${button('minus','−')}${button('plus','+')}</div>
        </div>
        <input aria-label="${t('Tempo')}" type="range" min="30" max="260" value="${state.tempo}">
        <div class="pr-row muted pr-small"><span>30</span><span>260</span></div>
      </section>
    </div>
    <div class="pr-column">
      <section class="panel pr-pattern">
        <h2>${t('Time signature')}</h2>
        <div class="pr-meters">${join([...new Set(patterns.map(p=>p.label))].map(label =>
          `<button type="button" data-meter="${label}">${label}</button>`))}</div>
        <div class="pr-groups"></div>
        <p class="pr-duration muted"></p>
      </section>
      <details class="panel pr-options">
        <summary>${t('Playback options')}</summary>
        <label><input type="checkbox" ${state.accent?'checked':''}> ${t('Accent group starts')}</label>
        <label>${t('Volume')} <input type="range" min="0" max="100" value="${state.volume}"></label>
      </details>
    </div>
  </div>`;
  const q = s => el.querySelector(s), ctrl = id => q('[data-pr="'+id+'"]');
  const start = ctrl('start'), readout = q('.pr-beat'), dots=q('.pr-pulses'), slider=q('.pr-controls input');
  let timer, frame, running = false, epoch=0, nextTime=0, beat=0, queue=[];
  ctrl('minus').setAttribute('aria-label',t('Decrease tempo'));
  ctrl('plus').setAttribute('aria-label',t('Increase tempo'));
  function tempo(value) {
    state.tempo = clampTempo(value);
    slider.value = state.tempo;
    slider.setAttribute('aria-valuetext',state.tempo+' BPM');
    q('.pr-bpm strong').textContent = state.tempo;
    const p = patterns[state.index];
    q('.pr-duration').textContent = t(p.unit === 4 ? 'Quarter notes' : 'Eighth notes')+' · '+
      (60*p.beats/state.tempo).toFixed(2)+' '+t('s')+' '+t('per bar');
    save(key,state);
  }
  function meter(index) {
    state.index=index;
    const p=patterns[index];
    for (const b of el.querySelectorAll('[data-meter]')) b.setAttribute('aria-pressed',String(b.dataset.meter===p.label));
    dots.innerHTML=join(Array.from({length:p.beats}, (_,i)=>`<span class="${p.starts.includes(i)?'group':''}"></span>`));
    const choices = patterns.filter(v=>v.label===p.label);
    const groups=q('.pr-groups');
    if (choices.length > 1) {
      groups.innerHTML=`<span class="muted">${t('Beat grouping')}</span><div class="pr-flow">${join(choices.map(v=>
        `<button type="button" data-group="${patterns.indexOf(v)}" aria-pressed="${v===p}">${v.groups.join('+')}</button>`))}</div>`;
    } else groups.textContent = p.groups.length>1 ? t('Beat grouping')+' · '+p.groups.join('+') : '';
    tempo(state.tempo);
    beat=0;
    if (running) { stop(); play(); }
  }
  function stop() {
    epoch++; running=false; clearInterval(timer); cancelAnimationFrame(frame);
    player.stop(); queue=[]; start.textContent=t('Start'); readout.textContent=t('Stopped');
    for (const dot of dots.children) dot.classList.remove('on');
  }
  async function play() {
    const id=++epoch;
    running=true;
    start.textContent=t('Stop');
    q('.pr-error').textContent='';
    readout.textContent=t('Starting…');
    try {
      const ctx=await player.start();
      if (id!==epoch) return;
      if (!ctx) throw Error('suspended');
      const p=patterns[state.index];
      beat=0; nextTime=ctx.currentTime+.04;
      function schedule() {
        const now=ctx.currentTime;
        if (nextTime<now-.03) nextTime=now+.025; // never burst missed beats
        while (nextTime < now+.11) {
          const i=beat%p.beats;
          const accent=state.accent && p.starts.includes(i);
          const vol=state.volume/100;
          if (vol) tone(ctx,accent?(i===0?1430:1120):830,nextTime,vol*(accent ? .43 : .28),.05,true);
          queue.push({time:nextTime,i,bar:Math.floor(beat/p.beats)+1});
          nextTime+=60/state.tempo; beat++;
        }
      }
      function paint() {
        if (id!==epoch) return;
        while (queue.length && queue[0].time<=ctx.currentTime) {
          const {i,bar}=queue.shift();
          [...dots.children].forEach((dot,j)=>dot.classList.toggle('on',i===j));
          readout.textContent=t('Bar')+' '+bar+' · '+t('Beat')+' '+(i+1);
        }
        frame=requestAnimationFrame(paint);
      }
      schedule(); timer=setInterval(schedule,25); paint();
    } catch {
      if (id===epoch) { stop(); q('.pr-error').textContent=t(audioError); }
    }
  }
  const hide=()=>{ if (document.hidden) stop(); };
  document.addEventListener('visibilitychange',hide);
  meter(state.index); stop();
  start.onclick=()=>running?stop():play();
  slider.oninput=()=>tempo(+slider.value);
  ctrl('minus').onclick=()=>tempo(state.tempo-1);
  ctrl('plus').onclick=()=>tempo(state.tempo+1);
  ctrl('tap').onclick=()=>{
    const value=tapTempo(taps,performance.now());
    if (value) tempo(value);
    ctrl('tap').textContent=t(value?'Tap tempo':'Tap again');
  };
  q('.pr-pattern').onclick=e=>{
    const b=e.target.closest('button');
    if (!b || b.getAttribute('aria-pressed')==='true') return;
    meter(b.dataset.group ? +b.dataset.group : patterns.findIndex(v=>v.label===b.dataset.meter));
    if (b.dataset.group) q('[data-group="'+state.index+'"]').focus({preventScroll:true});
  };
  q('[type=checkbox]').onchange=e=>{state.accent=e.target.checked; save(key,state);};
  q('.pr-options [type=range]').oninput=e=>{state.volume=+e.target.value; save(key,state);};
  return ()=>{ stop(); document.removeEventListener('visibilitychange',hide); };
}

function hunt(el, t) {
  const {preset, custom, capo}=tunerPreferences();
  const tuning=PRESETS.find(v=>v.id===preset);
  const notes=preset==='custom' ? custom : tuning?.notes.length ? tuning.notes : standard;
  const label=preset==='custom' ? t('Custom') : tuning?.notes.length ? t(tuning.name) : t('Standard E');
  let bounds=frets[0], lefty=false;
  let bag=[], target, answers, found, mistakes, helped, timeout;
  el.innerHTML=`<section class="panel pr-hunt">
    <div class="pr-row">
      <div><span class="eyebrow">${t('Find every')}</span><h2 class="pr-big" aria-live="polite"></h2></div>
      <div class="pr-flow">${metric(t('Found'),'hits','')}${metric(t('Mistakes'),'misses',0)}</div>
    </div>
    <div class="pr-row pr-small"><span class="pr-tuning muted"></span>
      <label>${t('Frets')} <select aria-label="${t('Frets')}">${join(frets.map(([lo,hi],i)=>`<option value="${i}">${lo}–${hi}</option>`))}</select></label>
    </div>
    <div class="pr-scroll"><div class="pr-board"></div></div>
    <p role="status" class="pr-status"></p>
    <div class="pr-row"><label class="pr-small"><input type="checkbox"> ${t('Left-handed')}</label>
      <div class="pr-flow">${button('hint',t('Hint'))}${button('skip',t('Skip'))}${primary('next',t('Next note'))}</div>
    </div></section>`;
  const q=s=>el.querySelector(s), board=q('.pr-board'), feedback=q('.pr-status');
  const ctrl=id=>q('[data-pr="'+id+'"]');
  function stats() {
    q('[data-score=hits]').textContent=found.size+' / '+answers.size;
    q('[data-score=misses]').textContent=mistakes;
    const complete=found.size===answers.size;
    for (const id of ['hint','skip']) ctrl(id).hidden=complete;
    ctrl('next').hidden=!complete;
    if (complete) feedback.textContent=t('Complete!')+(helped?' · '+t('Hint used'):'');
  }
  function draw() {
    const columns=Array.from({length:bounds[1]-bounds[0]+1},(_,i)=>bounds[0]+i);
    board.classList.toggle('pr-lefty',lefty);
    if (lefty) columns.reverse();
    board.style.setProperty('--columns',columns.length);
    const row=notes.slice().reverse().map((midi,r)=>{
      const string=r+1;
      return `<span class="pr-string">${names[(midi+capo)%12]}</span>`+join(columns.map(f=>{
        const id=string+':'+f, hit=found.has(id);
        return `<button type="button" class="pr-cell ${f===0?'open':''}" style="--weight:${1+r*.3}px"
          data-pos="${id}" aria-label="${t('String')} ${string}, ${t('Fret')} ${f}${hit?', '+names[target]:''}" aria-pressed="${hit}"><span>${hit?names[target]:'·'}</span></button>`;
      }));
    });
    board.innerHTML='<span></span>'+join(columns.map(f=>'<span class="pr-fret">'+f+'</span>'))+join(row);
    if (lefty) board.parentElement.scrollLeft=board.scrollWidth;
    else board.parentElement.scrollLeft=0;
    stats();
  }
  function next(first=false) {
    clearTimeout(timeout);
    if (!bag.length) {
      bag=shuffled([0,2,4,5,7,9,11].filter(n=>huntPositions(notes,capo,bounds,n).size));
      if (first && bag.includes(9)) bag.push(...bag.splice(bag.indexOf(9),1));
      else if (bag.length>1 && bag.at(-1)===target) bag.unshift(bag.pop());
    }
    target=bag.pop();
    found=new Set(); mistakes=0; helped=false;
    answers=huntPositions(notes,capo,bounds,target);
    q('.pr-big').textContent=names[target];
    q('.pr-tuning').textContent=label+' · '+t('Capo')+' '+capo;
    feedback.textContent='';
    draw();
  }
  function select(b,hint=false) {
    const id=b.dataset.pos;
    if (found.size===answers.size || found.has(id)) return;
    if (answers.has(id)) {
      if (hint) { helped=true; b.scrollIntoView({block:'nearest',inline:'nearest'}); }
      found.add(id); b.setAttribute('aria-pressed','true');
      b.setAttribute('aria-label',b.getAttribute('aria-label')+', '+names[target]);
      b.firstElementChild.textContent=names[target];
      feedback.textContent=t(hint?'Hint used':'Correct')+' · '+names[target];
    } else {
      mistakes++;
      const [s,f]=id.split(':').map(Number);
      feedback.textContent=names[(notes[notes.length-s]+capo+f)%12]+' · '+t('Try again');
      b.classList.add('wrong'); b.firstElementChild.textContent='×';
      clearTimeout(timeout);
      timeout=setTimeout(()=>board.querySelectorAll('.wrong').forEach(cell=>{
        cell.classList.remove('wrong'); cell.firstElementChild.textContent='·';
      }),500);
    }
    stats();
  }
  board.onclick=e=>{ const b=e.target.closest('[data-pos]'); if (b) select(b); };
  ctrl('next').onclick=()=>next();
  ctrl('skip').onclick=()=>next();
  ctrl('hint').onclick=()=>{
    const id=[...answers].find(pos=>!found.has(pos));
    if (id) select(q('[data-pos="'+id+'"]'),true);
  };
  q('select').onchange=e=>{bounds=frets[+e.target.value];bag=[];next();};
  q('input').onchange=e=>{lefty=e.target.checked;draw();};
  next(true);
  return ()=>clearTimeout(timeout);
}

// Only shapes that are playable as written in standard E, without a capo.
const shapes = {
  C:'x32010', G:'320003', D:'xx0232', A:'x02220',
  E:'022100', Am:'x02210', Em:'022000', Dm:'xx0231'
};
export function attackQuestion(answer) {
  const choices=shuffled(Object.keys(shapes).filter(c=>c!==answer)).slice(0,3);
  return {shape:shapes[answer], choices:shuffled([...choices,answer])};
}
function diagram(shape,t) {
  const bars=Array.from({length:5},(_,i)=>`<path d="M20 ${25+i*35}h180" stroke-width="${i===0?4:1}"/>`);
  const strings=[...shape].map((c,i)=>{
    const x=20+36*i;
    const token=c==='x'?'×':c==='0'?'○':'';
    return `<path d="M${x} 25v140"/>`+(token
      ? `<text x="${x}" y="16" text-anchor="middle" fill="currentColor" stroke="none">${token}</text>`
      : `<circle cx="${x}" cy="${25+(+c-.5)*35}" r="10" fill="currentColor"/>`);
  });
  const alt=[...shape].map((c,i)=>t('String')+' '+(6-i)+': '+(c==='x'?t('Muted'):c==='0'?t('Open'):t('Fret')+' '+c)).join(', ');
  return `<svg class="pr-diagram" role="img" aria-label="${alt}" viewBox="0 0 220 170" fill="none" stroke="currentColor">${join(bars)}${join(strings)}</svg>`;
}

function attack(el,t) {
  let bag=[], current, score=0, streak=0, best=0, count=0, duration=30, remaining, then;
  let state='setup', timer, delay;
  const key='gt.practice.attack.v1', q=s=>el.querySelector(s);
  const high=()=>Number(load(key)[duration])||0;
  function setup(){
    state='setup'; clearTimeout(delay); clearInterval(timer);
    el.innerHTML=`<section class="panel pr-centre"><h2 class="pr-large">${t('Open chords')}</h2>
      <p>${Object.keys(shapes).join(' · ')}</p><p class="muted">${t('Standard E · no capo')}</p>
      <p>${t('Identify the shape. Each correct answer scores 10 points.')}</p>
      <div class="pr-flow" aria-label="${t('Duration')}" role="group">${join([30,60,120].map(v=>button(String(v),v+' '+t('s'))))}</div>
      <p class="pr-best muted"></p>${primary('start',t('Start'))}</section>`;
    choose(duration);
  }
  function choose(value) {
    duration=value;
    for (const b of el.querySelectorAll('.pr-flow button')) b.setAttribute('aria-pressed',String(+b.dataset.pr===duration));
    q('.pr-best').textContent=t('Best score')+' · '+high();
  }
  function end(){
    state='done'; clearInterval(timer); clearTimeout(delay);
    save(key,{...load(key),[duration]:Math.max(score,high())});
    el.innerHTML=`<section class="panel pr-centre"><h2>${t('Round complete')}</h2>
      ${metric(t('Score'),'total',score,'pr-primary')}
      <div class="pr-flow">${metric(t('Correct'),'correct',score/10+' / '+count)}${metric(t('Best streak'),'best',best)}${metric(t('Best score'),'high',high())}</div>
      ${primary('again',t('Play again'))}${button('end',t('Duration'))}</section>`;
  }
  function update() {
    if (state!=='round') return;
    const left=remaining-(performance.now()-then);
    if (left<=0) { end(); return; }
    q('[data-score=time]').textContent=Math.ceil(left/1000)+' '+t('s');
  }
  function question(resume=false) {
    if (!resume) {
      if (!bag.length) {
        bag=shuffled(Object.keys(shapes));
        if(bag.at(-1)===current?.answer) bag.unshift(bag.pop());
      }
      const answer=bag.pop(); current={answer,...attackQuestion(answer)};
    }
    state='round';
    el.innerHTML=`<section class="panel pr-attack">
      <div class="pr-row">${metric(t('Score'),'score',score,'pr-primary')}${metric(t('Streak'),'streak',streak)}
      ${metric(t('Question'),'n',count+1)}${metric(t('Time left'),'time',Math.ceil(remaining/1000)+' '+t('s'))}</div>
      <div class="pr-question"><h2>${t('What chord is this?')}</h2>
        ${diagram(current.shape,t)}</div>
      <div class="pr-answers">${join(current.choices.map((c,i)=>button('answer'+i,'<small>'+(i+1)+'</small>'+c)))}</div>
      <div class="pr-status" role="status"></div>
      <div class="pr-flow">${button('pause',t('Pause'))}${button('skip',t('Skip'))}${button('end',t('End round'))}</div>
    </section>`;
    then=performance.now(); timer=setInterval(update,100);
    if (document.hidden) pause();
  }
  function answer(index) {
    update();
    if (state!=='round') return;
    clearInterval(timer); state='feedback'; remaining-=performance.now()-then;
    const correct=current.choices[index]===current.answer;
    count++; streak=correct?streak+1:0; best=Math.max(best,streak);
    if (correct) score+=10;
    q('[data-score=score]').textContent=score; q('[data-score=streak]').textContent=streak;
    q('.pr-status').textContent=t(index<0?'Skipped':correct?'Correct':'Incorrect')+' · '+current.answer;
    for (const b of el.querySelectorAll('button:not([data-pr="end"])')) b.disabled=true;
    delay=setTimeout(()=>question(),correct?250:600);
  }
  function pause() {
    update();
    if (state!=='round') return;
    clearInterval(timer); remaining-=performance.now()-then; state='paused';
    el.innerHTML=`<section class="panel pr-centre"><h2>${t('Paused')}</h2>${primary('resume',t('Resume'))}${button('end',t('End round'))}</section>`;
  }
  function onClick(e) {
    const id=e.target.closest('[data-pr]')?.dataset.pr;
    if (!id) return;
    if (id==='start'||id==='again') {
      score=streak=best=count=0;remaining=duration*1000;bag=[];question();
    } else if (id==='end') setup();
    else if (id==='resume') question(true);
    else if (id==='pause') pause();
    else if (id==='skip') answer(-1);
    else if (id.startsWith('answer')) answer(+id.slice(-1));
    else choose(+id);
  }
  function keydown(e) {
    if (document.querySelector('dialog[open]') || e.target.closest?.('input,select,textarea,[contenteditable]')) return;
    if (state==='round' && !e.repeat && !e.metaKey && !e.ctrlKey && !e.altKey && /^[1-4]$/.test(e.key)) {
      e.preventDefault(); answer(+e.key-1);
    }
  }
  function hide() { if (document.hidden) pause(); }
  el.addEventListener('click',onClick); window.addEventListener('keydown',keydown); document.addEventListener('visibilitychange',hide);
  setup();
  return ()=>{ clearInterval(timer); clearTimeout(delay); el.removeEventListener('click',onClick); window.removeEventListener('keydown',keydown); document.removeEventListener('visibilitychange',hide); };
}

function pitch(el,t) {
  const player=sound(), key='gt.practice.pitch.v1', q=s=>el.querySelector(s);
  const ctrl=id=>q('[data-pr="'+id+'"]');
  let volume=55, fixed=0, level=0, streak=0, pair, cents, higher, directions, state='setup';
  let plays, skipped, results, replays, index, delay, epoch=0;
  const total=20;
  function silence() { epoch++; player.stop(); clearTimeout(delay); }
  function setup() {
    silence(); state='setup';
    const last=load(key);
    el.innerHTML=`<section class="panel pr-centre">
      <h2 class="pr-large">${t('Pitch difference')}</h2>
      <p class="muted">${t('20 pairs')} · ${t('Choose the second tone’s direction.')}</p>
      <div class="pr-flow" role="group" aria-label="${t('Pitch difference')}">
        ${join([0,...offsets].map(v=>button('step'+v,v?v+'¢':t('Adaptive'))))}
      </div>
      <p class="pr-small muted"></p>
      <label class="pr-volume">${t('Volume')} <input type="range" min="1" max="100" value="${volume}"></label>
      ${primary('start',t('Start'))}
      ${Number.isInteger(last.correct)&&Number.isInteger(last.tried)?'<p class="muted">'+t('Last round')+' · '+last.correct+' / '+last.tried+'</p>':''}
    </section>`;
    q('input').oninput=e=>{volume=+e.target.value;};
    choose(fixed);
  }
  function choose(v) {
    fixed=v;
    for (const b of el.querySelectorAll('[data-pr^="step"]')) b.setAttribute('aria-pressed',String(+b.dataset.pr.slice(4)===fixed));
    q('.pr-small').textContent=fixed?'±'+fixed+'¢':t('Two correct answers narrow the gap. A miss widens it.');
  }
  function start() {
    level=streak=skipped=replays=index=0; results=[];
    directions=shuffled(Array.from({length:total},(_,i)=>i%2===0));
    next(); listen();
  }
  function next() {
    cents=fixed||offsets[level]; higher=directions[index]; plays=0;
    pair=pitchPair(52+Math.floor(Math.random()*17),cents,higher);
    present();
  }
  function present() {
    state='ready';
    el.innerHTML=`<section class="panel pr-pitch">
      <div class="pr-row">${metric(t('Question'),'n',(index+1)+' / '+total)}${metric(t('Correct'),'right',results.filter(r=>r.ok).length)}</div>
      <div class="pr-centre"><div class="pr-big">A → B</div><h2>${t('Is B higher or lower?')}</h2>
        ${primary('play',t('Play A → B'))}</div>
      <div class="pr-answers">${button('lower','↓ '+t('Lower'))}${button('higher','↑ '+t('Higher'))}</div>
      <div class="pr-status" role="status"></div>
      <div class="pr-flow pr-steps">${join(offsets.map(v=>`<span class="${v===cents?'current':''}">${v}¢</span>`))}</div>
      <div class="pr-flow">${button('pause',t('Pause'))}${button('skip',t('Skip'))}${button('end',t('End round'))}</div>
    </section>`;
    ctrl('lower').disabled=ctrl('higher').disabled=true;
  }
  async function listen() {
    if (state!=='ready' && state!=='heard') return;
    const id=++epoch;
    state='listening'; ctrl('play').disabled=ctrl('lower').disabled=ctrl('higher').disabled=true;
    q('.pr-status').textContent=t('Listening…');
    try {
      const ctx=await player.start();
      if (id!==epoch) return;
      if (!ctx) throw Error('suspended');
      const when=ctx.currentTime+.025;
      const pairNodes=pair.map((hz,i)=>tone(ctx,hz,when+i*.62,.18*volume/100,.43));
      pairNodes[1].onended=()=>{
        if (id!==epoch) return;
        state='heard'; if (plays++) replays++;
        ctrl('play').disabled=ctrl('lower').disabled=ctrl('higher').disabled=false;
        ctrl('play').textContent=t('Replay A → B'); q('.pr-status').textContent='';
      };
    } catch {
      if (id===epoch) {
        silence(); state='ready'; ctrl('play').disabled=false; q('.pr-status').textContent=t(audioError);
      }
    }
  }
  function answer(value) {
    if (value!==null && state!=='heard') return;
    if (!['listening','ready','heard'].includes(state)) return;
    if (value===null) { silence(); skipped++; }
    const ok=value===null?null:value===higher;
    if (ok!==null) results.push({cents,ok});
    if (!fixed) [level,streak]=nextLevel(level,streak,ok);
    state='feedback'; index++;
    q('[data-score=right]').textContent=results.filter(r=>r.ok).length;
    q('.pr-status').textContent=ok===null?t('Skipped'):t(ok?'Correct':'Incorrect')+' · '+t(higher?'B was higher':'B was lower');
    for (const b of el.querySelectorAll('button:not([data-pr="end"])')) b.disabled=true;
    delay=setTimeout(()=>index===total?finish():next(),800);
  }
  function finish() {
    silence(); state='done';
    const correct=results.filter(r=>r.ok).length;
    if (results.length) save(key,{correct,tried:results.length});
    el.innerHTML=`<section class="panel pr-centre">
      <h2>${t('Round complete')}</h2>
      ${metric(t('Correct'),'right',results.length?correct+' / '+results.length:t('No answers'),'pr-primary')}
      <div class="pr-flow">${metric(t('Skipped'),'skipped',skipped)}${metric(t('Replays'),'replays',replays)}</div>
      ${join(offsets.map(v=>{
        const group=results.filter(r=>r.cents===v);
        return group.length?'<div>'+v+'¢ · '+group.filter(r=>r.ok).length+' / '+group.length+'</div>':'';
      }))}
      ${primary('again',t('Play again'))}${button('end',t('Pitch difference'))}
    </section>`;
  }
  function pause() {
    if (!['listening','ready','heard'].includes(state)) return;
    silence(); state='paused';
    el.innerHTML=`<section class="panel pr-centre"><h2>${t('Paused')}</h2>${primary('resume',t('Resume'))}${button('end',t('End round'))}</section>`;
  }
  function onClick(e) {
    const id=e.target.closest('[data-pr]')?.dataset.pr;
    if (!id) return;
    if (id.startsWith('step')) choose(+id.slice(4));
    else if (id==='start'||id==='again') start();
    else if (id==='end') setup();
    else if (id==='play') listen();
    else if (id==='lower'||id==='higher') answer(id==='higher');
    else if (id==='skip') answer(null);
    else if (id==='pause') pause();
    else if (id==='resume') present();
  }
  const hide=()=>{ if (document.hidden) pause(); };
  el.addEventListener('click',onClick); document.addEventListener('visibilitychange',hide);
  setup();
  return ()=>{silence(); el.removeEventListener('click',onClick); document.removeEventListener('visibilitychange',hide);};
}
