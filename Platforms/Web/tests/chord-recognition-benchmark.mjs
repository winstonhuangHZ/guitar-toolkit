// Raw detector benchmark, independent of UI and microphone permission.
import {library} from '../chords.js';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {execFileSync} from 'node:child_process';
import {cpus} from 'node:os';
import {pathToFileURL} from 'node:url';

const [split,...paths] = process.argv.slice(2);
if (!['dev','reserved'].includes(split)||!paths.length) throw Error('Expected dev|reserved and one or more module paths');
const hash = x => createHash('sha256').update(x).digest('hex');
const fileHash = path => hash(readFileSync(path));
const size = 8192, rate = 48000, trials = [], recordings = {};
function add(id,kind,truth,samples) {
  if (samples.length!==size) throw Error(id);
  trials.push({id,kind,truth,samples,sha256:hash(Buffer.from(samples.buffer,samples.byteOffset,samples.byteLength))});
}
function pluck(id,notes,kind,root) {
  let s = parseInt(hash(split+':1:'+id).slice(0,8),16);
  const rand=()=> (s=(Math.imul(s,1664525)+1013904223)>>>0)/4294967296;
  const x=new Float32Array(size);
  const level=0.04+rand()*0.12, slope=0.8+rand()*0.8;
  for (const [i,m] of notes.entries()) {
    const f=440*2**((m-69+(rand()-.5)*.1)/12);
    const weak=[3,4].includes((m-root+120)%12)&&kind==='weakThird';
    const amp=level*(.55+rand()*.45)*(weak?.21:1);
    const age=.105-i*.014+rand()*.02;
    const stiffness=rand()*0.00008;
    for(let h=1;h<=8;h++){
      const a=amp*(.62+.38*rand())/h**slope*(h===1&&kind==='weakFundamental'?.14:1);
      const w=2*Math.PI*f*h*Math.sqrt(1+stiffness*h*h);
      const phase=rand()*Math.PI*2,decay=1.5+rand()*2+.4*h;
      for(let k=0;k<size;k++){
        const t=age+k/rate;
        x[k]+=a*Math.exp(-t*decay)*Math.sin(w*t+phase);
      }
    }
  }
  const noise=kind==='noise'?level:kind==='noisy'?level*.25:0;
  if(noise)for(let k=0;k<size;k++) x[k]+=noise*(2*rand()-1);
  return x;
}
for(const {key,root,shapes} of library){
  if(root%2!==Number(split==='reserved'))continue;
  for(const [i,shape] of shapes.entries()){
    const kinds=['clean','weakFundamental','noisy'];
    if(['major','minor'].includes(key))kinds.push('weakThird');
    for(const kind of kinds){
      const id=[root,key,i,kind].join(':');
      add(id,kind,[root,key],pluck(id,shape.notes.filter(n=>n!==null),kind,root));
    }
  }
}
for(let i=0;i<60;i++){
  const m=40+(i%36);
  for(const [kind,notes] of [['single',[m]],['noise',[]],['dyad',[m,m+[2,3,4,6,10][i%5]]]]){
    const id=kind+':'+i;
    add(id,kind,null,pluck(id,notes,kind));
  }
}
if(split==='reserved'&&process.env.GADA){
  const files=['TBJ0BS_Am_open_1_ID4_4','TBJ0BS_C_open_1_ID4_3','TBJ0BS_Dm_open_1_ID4_4','TBJ0BS_F_open_1_ID1_3',
  'VintageV300VSB_Am_open_1_ID1_3','VintageV300VSB_C_open_1_ID1_7','VintageV300VSB_Dm_open_1_ID1_7','VintageV300VSB_F_open_1_ID4_3'];
  for(const file of files){
    const path=join(process.env.GADA,file+'.wav');
    recordings[file]=fileHash(path);
    const data=execFileSync('ffmpeg',['-v','error','-i',path,'-ac','1','-ar','48000','-f','f32le','pipe:1']);
    const x=new Float32Array(data.buffer,data.byteOffset,data.length/4);
    let peak=0;
    for(const v of x)peak=Math.max(peak,Math.abs(v));
    const onset=x.findIndex(v=>Math.abs(v)>=.08*peak);
    const truth={C:[0,'major'],F:[5,'major'],Dm:[2,'minor'],Am:[9,'minor']}[file.split('_')[1]];
    for(let i=0;i<9;i++){
      const start=onset+4800+i*8640;
      add(file+':'+i,'GADA',truth,x.slice(start,start+size));
    }
  }
}
const mask=trials.map(({samples,...meta})=>meta);
const results=[];
for(const path of paths){
  const sha256=fileHash(path);
  const {createDetector}=await import(pathToFileURL(path));
  const run=createDetector(rate);
  for(const {samples} of trials.slice(0,32))run(samples.slice());
  const groups={},confusion={},clips={},rows=[];
  for(const {id,kind,truth,samples} of trials){
    const copy=samples.slice();
    const t=performance.now(),p=run(copy),ms=performance.now()-t;
    if(p!==null&&(!Number.isInteger(p.root)||p.root<0||p.root>11||typeof p.quality!=='string'||!Number.isFinite(p.confidence)||p.confidence<0||p.confidence>1))throw Error(id+' invalid prediction '+JSON.stringify(p));
    const exact=truth?truth[0]===p?.root&&truth[1]===p?.quality:null;
    rows.push({id,p,ms,exact});
    const keys=[kind];
    if(truth&&kind!=='GADA'){
      keys.push('synthetic');
      if(['major','minor'].includes(truth[1]))keys.push(kind+'Triads');
      if(truth[1]==='power')keys.push('powerAll');
    }
    if(['single','noise'].includes(kind))keys.push('negative');
    if(kind==='GADA'){
      const clip=id.split(':')[0];
      clips[clip]=(clips[clip]??0)+Number(exact);
    }
    for(const k of keys){
      const g=groups[k]??={total:0,named:0,exact:truth?0:null,wrongRoot:0};
      g.total++; g.named+=Number(!!p);
      if(truth){g.exact+=Number(exact);g.wrongRoot+=Number(!!p&&truth[0]!==p.root);}
    }
    const bucket=kind==='GADA'?'GADA':truth?.[1]??kind;
    const q=confusion[bucket]??={};
    const label=p?.quality??'blank';
    q[label]=(q[label]??0)+1;
  }
  if(fileHash(path)!==sha256)throw Error('Detector changed during run');
  const times=rows.map(x=>x.ms).sort((a,b)=>a-b);
  const p95=times[Math.ceil(times.length*.95)-1];
  const majority=Object.keys(clips).length?Object.values(clips).filter(n=>n>=5).length:null;
  const {cleanTriads:c,negative:n}=groups;
  const advance=split==='reserved'&&majority!==null?c.exact>=.75*c.total&&n.named<=.05*n.total&&majority>=6:null;
  const summary={path,sha256,groups,clips,majority,p95,advance};
  console.error(JSON.stringify(summary));
  results.push({...summary,confusion,rows});
}
console.log(JSON.stringify({split,rate,size,node:process.version,cpu:cpus()[0].model,
  scorer:fileHash(new URL(import.meta.url)),library:fileHash(new URL('../chords-data.js',import.meta.url)),
  recordings,maskHash:hash(JSON.stringify(mask)),mask,results}));
