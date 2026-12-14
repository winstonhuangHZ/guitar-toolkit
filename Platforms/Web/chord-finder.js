import { rms, startMicrophone } from './audio.js';
import { qualities } from './chords-data.js';

// At ~20 frames/s: require two successive votes and tolerate one outlier.
// Do not bridge silence or dropped frames (e.g. a backgrounded tab).
export function createTracker() {
  let last, current=null, previousTime, misses=0;
  return (vote,level,now)=>{
    if(!(level>0.001) || now-previousTime>180) {
      current=last=null;misses=0;
    }
    previousTime=now;
    if(!(level>0.001))return null;
    const valid=Number.isInteger(vote?.root) && vote.root>=0 && vote.root<12 &&
      Object.hasOwn(qualities,vote.quality) && Number.isFinite(vote.confidence) && vote.confidence>0;
    const key=valid ? vote.root+':'+vote.quality : null;
    if(key && (key===last || key===current?.key)){
      current={...vote,key};misses=0;
    }else if(++misses>=2)current=null;
    last=key;
    return current;
  };
}

export function mountFinder(root,names) {
  root.innerHTML=`<header><h1>Find Chord</h1><p>Strum once and let the strings ring. Audio stays on this device.</p></header>
    <section class="panel cf-panel">
      <div class="cc-between"><h2 class="eyebrow">Live chord</h2>
        <div class="cf-input">Input <meter min="0" max="1" value="0" aria-label="Microphone level"></meter></div></div>
      <div class="cf-result" role="status" aria-atomic="true">
        <strong>—</strong><span>Ready to listen</span><p>&nbsp;</p>
      </div>
      <button class="button-primary">Start listening</button>
    </section>`;
  const button=root.querySelector('button'), meter=root.querySelector('meter');
  const [name,description,tones]=root.querySelector('.cf-result').children;
  let active,shown;
  function display(status,match) {
    const id=match?.key??status;
    if(shown===id)return;
    shown=id;
    const [suffix,quality,intervals]=match?qualities[match.quality]:[];
    name.textContent=match?names[match.root]+suffix:'—';
    name.style.setProperty('--fit',(120/Math.max(3,name.textContent.length))+'cqi');
    description.textContent=match?quality:status;
    // These are inferred chord tones, not independently measured strings.
    tones.textContent=match?'Chord tones · '+intervals.map(i=>names[(match.root+i)%12]).join('  '):'\u00a0';
  }
  function stop(status='Ready to listen'){
    const session=active;
    active=null;
    session?.cancel?.();
    meter.value=0;
    button.textContent='Start listening';
    display(status);
  }
  button.onclick=()=>{
    if(active)return stop();
    const session=active={};
    const track=createTracker();
    let factory,detect;
    button.textContent='Stop listening';
    display('Waiting for microphone…');
    import('./chord-detector.js').then(module=>{
      factory=module.createDetector;
      if(typeof factory!=='function')throw Error();
    }).catch(()=>{if(active===session)stop('Detector unavailable. Reload and try again.')});
    session.cancel=startMicrophone({
      fftSize:8192,
      onReady(){if(active===session)display('Listening…')},
      onFrame(samples,rate){
        if(active!==session)return;
        const level=rms(samples);
        meter.value=Math.min(1,Math.sqrt(level*5));
        if(!factory)return display('Loading detector…');
        detect??=factory(rate);
        const vote=detect(samples);
        const match=track(vote,level,performance.now());
        display(level<=0.001?'No signal · strum a chord':vote?'Listening…':'Uncertain · let the chord ring',match);
      },
      onError(error){
        if(active===session)stop(error.name==='NotAllowedError'?'Microphone blocked. Allow access in browser settings.':error.message);
      }
    });
  };
  return ()=>{stop();root.replaceChildren()};
}
