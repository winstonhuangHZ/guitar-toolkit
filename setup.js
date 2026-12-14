import { PRESETS, tunerPreferences } from './tuner.js';
import { startMicrophone, detectPitch, midiHz, cents } from './audio.js';

// Shared behaviour reference: native GuitarSetup, v0.10.2-rc.2. No audio is persisted.
const factor = { mm: 1, inch: 25.4 / 64 };
const points = ['relief', 'bass', 'treble'];
const bridges = ['fixed', 'individual', 'shared', 'tom'];
const strings = [6, 5, 4, 3, 2, 1];

function number(text) {
  if (typeof text !== 'string') return null;
  const clean = text.trim().replace('−', '-').replace(',', '.');
  return clean.length <= 12 && /^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(clean) ? Number(clean) : null;
}

export function millimetres(point, entry) {
  const value = number(entry?.text);
  if (value === null || !points.includes(point)) return null;
  const mm = value * factor[entry.unit];
  return (point === 'relief' ? mm >= 0 && mm <= 5 : mm > 0 && mm <= 20) ? mm : null;
}

function offset(text) {
  const value = number(text);
  return value !== null && Math.abs(value) <= 100 ? value : null;
}

export function saddleAdvice(bridge, offsets, n) {
  const value = offset(offsets[n]);
  if (value === null) return 'incomplete';
  if (bridge === 'fixed' || !bridges.includes(bridge)) return 'observe';
  const direction = x => Math.abs(x) <= 2 ? 'close' : x > 0 ? 'lengthen' : 'shorten';
  if (bridge === 'shared') {
    const other = offset(offsets[n % 2 ? n + 1 : n - 1]);
    if (other === null) return 'incomplete';
    if (direction(value) !== direction(other)) return 'compromise';
  }
  return direction(value);
}

export function reliefCheck(entry) {
  const gap = millimetres('relief', entry);
  if (gap === null) return 'missing';
  if (gap === 0) return 'zero';
  return gap >= 1 ? 'large' : 'compare'; // repeat check only, not a universal target
}

export function setupKey(profile, bridge, notes, reference) {
  return 'gt.setup.v1.' + JSON.stringify([profile, bridge, notes, reference]);
}

export function octaveError(open, fretted) {
  if (!(open > 0 && fretted > 0)) return null;
  const error = 1200 * Math.log2(fretted / (2 * open));
  return Math.abs(error) <= 100 ? error : null;
}

function format(value) { return String(+value.toFixed(4)); }
function signed(value) { return (value > 0 ? '+' : '') + format(value); }
function escapeText(value) {
  return String(value ?? '').replaceAll('&', '&amp;').replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;').replaceAll('"', '&quot;');
}
function fresh() { return { stage: 0, readings: {}, errors: {}, baseline: {}, notes: '', name: '' }; }
function read(key) {
  try {
    const value = JSON.parse(localStorage.getItem(key));
    return value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  } catch { return {}; }
}
function loadSheet(key) {
  const raw = read(key);
  const s = fresh();
  for (const point of points) {
    const entry = raw.readings?.[point];
    if (typeof entry?.text === 'string' && ['mm', 'inch'].includes(entry.unit)) s.readings[point] = entry;
    if (Number.isFinite(raw.baseline?.[point]) && millimetres(point, { text:format(raw.baseline[point]), unit:"mm" }) !== null) s.baseline[point] = raw.baseline[point];
  }
  for (const n of strings) if (typeof raw.errors?.[n] === 'string') s.errors[n] = raw.errors[n];
  if ([0, 1, 2, 3, 4].includes(raw.stage)) s.stage = raw.stage;
  for (const key of ['notes', 'name']) if (typeof raw[key] === 'string') s[key] = raw[key];
  return s;
}

function neckDiagram(stage, zh) {
  const relief = stage === 1;
  const positions = relief ? [21, 204, 410] : [20, 316];
  const captions = relief ? (zh ? ['变调夹 · 1', '间隙 · 8', '最后一品'] : ['Capo · 1', 'Gap · 8', 'Last fret'])
    : (zh ? ['上弦枕', '弦高 · 12'] : ['Nut', 'Height · 12']);
  const path = relief ? 'M18 42 Q216 98 413 42' : 'M18 42 H413';
  const y = relief ? 69 : 42;
  const x = positions[1];
  return `<svg class="gs-neck" viewBox="0 0 432 92" aria-hidden="true">
    <path d="${path}" stroke="currentColor" opacity=".28" fill="none" stroke-width="4"/>
    <path d="${relief ? 'M16 30 H416' : 'M16 29 L416 5'}" stroke="currentColor" stroke-width="1.8"/>
    ${positions.map((px, i) => `<path d="M${px-5} ${i===1?y:42} v-5 q5 -10 10 0 v5" fill="currentColor" opacity=".54"/>
      <text x="${px}" y="89" fill="currentColor" text-anchor="${!i?'start':i===1?'middle':'end'}">${captions[i]}</text>`).join('')}
    <path d="M${x} ${relief?33:14} V${y-13} m-4 -4 4 4 4 -4 M${x-4} ${relief?37:18} l4 -4 4 4" stroke="var(--accent, currentColor)" stroke-width="2" fill="none"/>
    ${relief ? '<path d="M15 7 h12 v20 H15z M410 8 v15 m-6 -6 6 6 6 -6" fill="none" stroke="currentColor" stroke-width="2"/>' : ''}
  </svg>`;
}

export function mount(container) {
  const opts = read('gt.setup.preferences.v1');
  const tuner = tunerPreferences();
  let zh = typeof opts.zh === 'boolean' ? opts.zh : document.documentElement.lang.startsWith('zh');
  let bridge = bridges.includes(opts.bridge) ? opts.bridge : 'fixed';
  let profile = [1, 2, 3].includes(opts.profile) ? opts.profile : 1;
  let unit = opts.unit === 'inch' ? 'inch' : 'mm';
  const reference = Number.isFinite(tuner.reference) ? tuner.reference : 440;
  let notes = [40, 45, 50, 55, 59, 64], name = 'Standard E', unavailable = false;
  const key = () => setupKey(profile, bridge, unavailable ? [tuner.preset] : notes, reference);
  const sheets = new Map();
  let s, disposed = false, noStorage = false, stopMic, session = 0;
  const $ = selector => container.querySelector(selector);
  const t = (en, cn) => zh ? cn : en;
  const stages = () => zh ? ['准备', '琴颈弧度', '弦高', '八度音准', '复查'] : ['Prepare', 'Neck relief', 'String height', 'Intonation', 'Recheck'];
  const names = () => zh ? ['固定琴桥 / 未知', '独立弦鞍', '三组共用弦鞍', 'Tune-o-matic'] :
    ['Acoustic / unknown', 'Individual saddles', 'Three shared saddles', 'Tune-o-matic'];
  const labels = () => zh ? ['8 品间隙', '6 弦 · 第 12 品', '1 弦 · 第 12 品'] :
    ['Gap at fret 8', 'Bass side · fret 12', 'Treble side · fret 12'];
  const lengthUnit = u => u === 'mm' ? 'mm' : '/64″';
  const length = (mm, u = unit) => mm == null ? '—' : format(mm / factor[u]) + ' ' + lengthUnit(u);
  const mm = p => millimetres(p, s.readings[p]);
  const measured = () => points.every(p => mm(p) !== null);
  const hasBaseline = () => points.every(p => Number.isFinite(s.baseline[p]));
  const chosen = (a,b) => a === b ? ' selected' : '';
  const noteAt = n => {
    if (unavailable) return '—';
    const midi = notes[6 - n];
    return ['C','C♯','D','D♯','E','F','F♯','G','G♯','A','A♯','B'][midi % 12] + (Math.floor(midi / 12) - 1);
  };
  function save() {
    sheets.set(key(), s);
    try {
      localStorage.setItem(key(), JSON.stringify(s));
      localStorage.setItem('gt.setup.preferences.v1', JSON.stringify({ bridge, profile, unit, zh }));
    } catch { noStorage = true; }
    const state = $('[data-storage]');
    if (state) state.textContent = noStorage ? t('Not saved · browser storage unavailable', '浏览器存储不可用，未保存') :
      t('Saved in this browser', '已保存到此浏览器');
  }
  function open() {
    s = sheets.get(key()) || loadSheet(key());
    render();
  }
  function stop() {
    session++;
    if (stopMic) stopMic();
    stopMic = null;
  }

  function measure(p) {
    const label = labels()[points.indexOf(p)];
    const entry = s.readings[p];
    const text = !entry ? '' : entry.unit === unit ? entry.text : mm(p) === null ? '' : format(mm(p) / factor[unit]);
    return `<div><label class="gs-measure">${label}
      <span><input type="text" aria-label="${label}" aria-describedby="gs-${p}-details" data-point="${p}" inputmode="decimal" autocomplete="off" placeholder="—" maxlength="12" value="${escapeText(text)}"><b>${lengthUnit(unit)}</b>${p === 'relief' ? '<strong data-check></strong>' : ''}</span>
      </label><small id="gs-${p}-details" class="gs-dim"></small></div>`;
  }

  function remarks() {
    return `<div class="panel gs-notes"><label for="gs-notes" class="eyebrow">${t('Setup notes','调整笔记')}</label>
      <textarea id="gs-notes" rows="4" maxlength="1500" data-text="notes" placeholder="${t('String gauge, buzzing, playing feel…','弦径、打品、手感…')}"></textarea>
      <small class="gs-dim" data-storage></small>
      <button type="button" class="gs-clear" data-op="clear">${t('Clear this worksheet','清空此表')}</button></div>`;
  }
  function stageContent() {
    if (s.stage === 0) return `
      <label class="gs-name">${t('Guitar name','吉他名称')}
        <input type="text" data-text="name" maxlength="80"  placeholder="${t('Optional, e.g. Telecaster','选填，例如 Telecaster')}">
      </label>
      <ol class="gs-list">
        <li>${t('Fit your usual strings, stretch them in and tune to pitch in playing position.', '装好常用琴弦，拉伸至音高稳定，以演奏姿势调准空弦。')}</li>
        <li>${t('Set out a capo, feeler gauges and a string action ruler. The mic measures pitch, not gaps.', '准备变调夹、塞尺和弦距尺。麦克风只能测音高，不能测量间隙。')}</li>
        <li>${t('Record your starting measurements before you adjust anything.', '先记录原始数据，再决定是否调整。')}</li>
      </ol>`;
    if (s.stage === 1) return `
      <p>${t('Capo fret 1. Hold the sixth string at the last fret (22 if yours has 22). Slide a feeler gauge from the metal crown of fret 8 to the underside of the string without lifting it.', '在第 1 品夹上变调夹，将第 6 弦按在最后一品（22 品吉他即第 22 品）。用塞尺测量第 8 品金属品丝顶部与琴弦下缘的间隙，勿将弦顶起。')}</p>
      ${neckDiagram(1, zh)}${measure('relief')}`;
    if (s.stage === 2) return `
      <p>${t('Remove the capo and retune. With both strings open, measure from the top of fret 12 to the underside of each outside string. Do not use fret-17 specs here.', '取下变调夹并重新调音。保持空弦，测量第 12 品品丝顶部到两根外侧弦下缘的距离。请勿套用第 17 品的数据。')}</p>
      ${neckDiagram(2, zh)}
      <div class="gs-paired">${measure('bass')}${measure('treble')}</div>`;
    if (s.stage === 3) return `
      <p>${t('Tune each open string, then fret at 12 with normal pressure. Repeat with the same attack. Enter the difference from a perfect octave: sharp is positive, flat is negative.', '先调准空弦，再用正常力度按第 12 品。以相同力度重复拨弦。记录相对纯八度的偏差：偏高为正，偏低为负。')}</p>
      ${unavailable || Number(tuner.capo || 0) !== 0 ? `<p class="gs-dim">${t('To use the mic, choose a six-string guitar tuning and no capo in Tuner. Manual entry works below.', '如需麦克风，请在调音器选择六弦吉他并将变调夹设为零。也可以手动输入。')}</p>` : `
      <div class="gs-capture"><label>${t('String','琴弦')} <select data-capture-string>${strings.map(n => `<option value="${n}">${n} · ${noteAt(n)}</option>`).join('')}</select></label>
        <button class="button-secondary" data-op="mic">${t('Measure with mic','用麦克风测量')}</button>
        <button class="button-primary" data-op="use" hidden>${t('Use reading','采用读数')}</button>
        <span role="status" data-mic-state></span></div>`}
      <div class="gs-cents">${strings.map(n => `<label>${t('String','第')} ${n}${zh?' 弦':''} · ${noteAt(n)}
        <span><input type="text" maxlength="12" data-cent="${n}" placeholder="±" aria-label="${t('String','第')} ${n}${zh?' 弦偏差':' cents'}" value="${escapeText(s.errors[n])}">¢</span>
        <small class="gs-dim" data-advice="${n}"></small></label>`).join('')}</div>
      <p class="gs-dim">${t('±2¢ is the comparison tolerance, not a factory specification.', '±2 音分仅用于辅助比较，不是出厂标准。')}</p>`;
    return `
      <div class="gs-summary"><table><thead><tr><th>${t('Reading','项目')}</th><th>${t('Before','基准')}</th><th>${t('Now','当前')}</th><th>Δ ${lengthUnit(unit)}</th></tr></thead>
      <tbody>${points.map((p,i) => `<tr><th>${labels()[i]}</th><td>${length(s.baseline[p])}</td><td>${length(mm(p))}</td><td>${mm(p) !== null && hasBaseline() ? signed((mm(p) - s.baseline[p]) / factor[unit]) : '—'}</td></tr>`).join('')}</tbody></table></div>
      <p>${t('Retune, play every fret and try open chords and bends. Listen for buzz or notes choking out. Revisit the readings after each change.', '重新调音，逐品弹奏，试试开放和弦和推弦。留意打品和断音。每次调节后重新测量。')}</p>`;
  }

  function guide() {
    const relief = reliefCheck(s.readings.relief);
    if (s.stage > 0 && relief === 'large') return [
      t('Unusually large gap', '间隙异常偏大') + ' · ' + length(mm('relief'), 'mm'),
      t('Check the decimal point and units. Retune and repeat the measurement. If confirmed above your model’s spec, follow the maker’s instructions to reduce relief at the truss rod before changing saddle height or intonation. Retune and measure again. Stop and ask a technician if unsure or the rod resists.',
        '核对小数点和单位，调准音高后重新测量。确认超过对应琴款的规格后，先按厂商说明用琴颈调节杆减小弧度，再调整弦高或八度音准。重新调音并复测。如果调节杆有阻力或不确定，请停下并咨询技师。'),
      t('Example only: Fender lists 0.20–0.30 mm for Stratocasters using this method, depending on neck radius. Follow your own model’s spec.', '仅供参考：Fender 对 Stratocaster 采用该方法，按指板弧度给出 0.20–0.30 mm 的建议值。请以自己琴款的规格为准。')
    ];
    if (s.stage > 0 && relief === 'zero') return [t('Check for back-bow','检查琴颈是否反弓'),
      t('A zero gap can mean a straight neck or back-bow. Check your model’s procedure and retest before adjusting. Do not use the truss rod to set string height.', '间隙为零可能是琴颈平直，也可能是反弓。先按对应琴款的说明复测。不要用琴颈调节杆调节弦高。')];
    const title = t('Recommended next','下一步建议');
    if (s.stage === 0) return [title,t('Choose the matching bridge above. Tune first, then measure neck relief with the capo on fret 1.', '在上方选择对应琴桥，先调准音高，再将变调夹夹在第 1 品测量琴颈弧度。')];
    if (relief === 'missing') return [title,t('Enter the gap at fret 8 before changing the bridge. Check the units on your feeler gauge.', '调整琴桥前，请先输入第 8 品间隙，并核对塞尺的单位。')];
    if (s.stage === 1) return [title,t('Compare with your maker’s spec at the same frets. If the relief is right, remove the capo, retune and check both outside strings at fret 12.', '与厂商相同品位的标准进行比较。若弧度合适，取下变调夹并调音，测量第 12 品处两根外侧琴弦的弦高。')];
    if (!measured()) return [title,t('Measure both outer strings at fret 12 before adjusting the bridge.', '调整琴桥前，先测量第 12 品两根外侧弦的弦高。')];
    if (!hasBaseline()) return [title,t('Save these readings so you can compare them after a change.', '先保存基准，方便在调整后比较。')];
    if (s.stage === 2) return [title, {
      fixed:t('If the height feels wrong, have the neck and saddle checked. Do not file a fixed saddle.', '若手感不合适，请技师检查琴颈和弦鞍。不要自行打磨固定弦鞍。'),
      individual:t('Check the saddles against the fretboard curve. Make small changes, retune and check for buzz.', '按指板弧度检查各弦鞍位置。微调后，重新调音并检查打品。'),
      shared:t('Each barrel supports two strings. Recheck both after every small height change.', '每个弦鞍支撑两根琴弦，每次微调弦高后都要复查两根弦。'),
      tom:t('Thumbwheels set bridge height; individual saddle screws set intonation. Retune before checking octaves.', '拇指轮用于调琴桥高度，各弦鞍螺钉用于调八度音准。调准空弦后再测八度。')
    }[bridge]];
    if (strings.some(n => offset(s.errors[n]) === null)) return [title,t('Check each string twice and record any missing octave readings.', '每根弦测两次，补齐八度音准读数。')];
    if (strings.some(n => saddleAdvice(bridge,s.errors,n) === 'compromise')) return [title,t('The two strings disagree. Recheck both rather than averaging them or turning the barrel for just one.', '同一弦鞍的两根弦结果不一致。请复查，不要取平均值，或只按其中一根弦调整。')];
    if (strings.some(n => Math.abs(offset(s.errors[n])) > 2)) return [title,bridge === 'fixed' ?
      t('If the offset repeats, have the nut, action and saddle inspected. Do not shift or file a fixed saddle.', '若偏差反复出现，请技师检查上弦枕、弦高和弦鞍。不要移动或打磨固定弦鞍。') :
      t('Repeat the flagged notes. If consistent, follow the direction in Intonation. Retune and measure after every small change.', '复测标出的音符。若结果一致，按八度音准页面提示的方向微调。每次调整后重新调音并复测。')];
    return [title,t('Play across the neck. If the guitar feels right and rings cleanly, keep your notes and stop here.', '在整个指板上试奏。如果手感舒适、发音干净，保留记录即可。')];
  }

  function refresh() {
    save();
    const check = reliefCheck(s.readings.relief);
    const warning = check === 'large' || check === 'zero';
    const present = s.readings.relief?.text?.trim();
    for (const input of container.querySelectorAll('[data-point]')) {
      const p = input.dataset.point;
      const invalid = mm(p) === null && Boolean(s.readings[p]?.text.trim());
      input.setAttribute('aria-invalid', String(invalid));
      const detail = $('#gs-' + p + '-details');
      detail.textContent = invalid ? (p === 'relief' ?
        t('Enter 0–5 mm or equivalent.', '请输入 0 至 5 mm 或等值数据。') :
        t('Enter a positive height up to 20 mm.', '请输入大于零且不超过 20 mm 的弦高。')) :
        mm(p) === null ? '' : '≈ ' + length(mm(p), unit === 'mm' ? 'inch' : 'mm');
    }
    const [title, message, note] = guide();
    const flag = $('[data-check]');
    if (flag) flag.textContent = warning ? t('Recheck', '需复测') : '';
    const area = $('[data-guidance]');
    area.classList.toggle('gs-warning', warning && s.stage > 0);
    area.querySelector('strong').textContent = title;
    area.querySelector('p').textContent = message;
    area.querySelector('small').textContent = note || '';
    area.querySelector('small').hidden = !note;
    const back = $('[data-op="review"]');
    back.hidden = !(s.stage > 1 && (warning || check === 'missing'));
    $('[data-op="next"]').hidden = s.stage === 4 || (s.stage > 0 && (warning || (check === 'missing' && present)));
    const snap = $('[data-op="save"]');
    if (snap) snap.disabled = !measured();
    const help = {
      close:t('Within ±2¢','在 ±2 音分内'),
      observe:t('Record only. Check the setup if it persists.', '仅记录。如果偏差持续，请检查配置。'),
      incomplete:t('Check both strings on this saddle.', '请测量该弦鞍上的两根弦。'),
      compromise:t('Compromise needed. Check both strings again.', '需要折中。请复测两根弦。'),
      lengthen:t('Sharp: if repeatable, lengthen away from the nut.', '偏高：若复测一致，将弦鞍移离上弦枕以加长弦长。'),
      shorten:t('Flat: if repeatable, shorten towards the nut.', '偏低：若复测一致，将弦鞍移向上弦枕以缩短弦长。')
    };
    for (const input of container.querySelectorAll('[data-cent]')) {
      const n = Number(input.dataset.cent);
      const invalid = offset(input.value) === null && input.value.trim().length > 0;
      input.setAttribute('aria-invalid', String(invalid));
      const hint = $('[data-advice="' + n + '"]');
      hint.textContent = invalid ? t('Enter −100 to +100¢.', '请输入 −100 至 +100 音分。') :
        !input.value.trim() ? '' : check !== 'compare' ? t('Check relief first.', '先检查琴颈弧度。') :
        help[saddleAdvice(bridge, s.errors, n)];
    }
  }

  function render() {
    stop();
    container.innerHTML = `<section class="gs-work" lang="${zh ? 'zh-Hans' : 'en'}">
      <div class="gs-top"><div><h1>${t('Guitar Setup', '吉他调整')}</h1>
        <div class="gs-dim gs-sub" data-tuning></div></div>
        <button class="gs-lang" data-op="lang" aria-label="${t('Setup language: use Simplified Chinese','调整表语言：切换至英语')}">${t('简体中文','English')}</button>
      </div>
      <div class="gs-options">
        <label>${t('Bridge type','琴桥类型')}<select data-pref="bridge">${bridges.map((b,i)=>`<option value="${b}"${chosen(b,bridge)}>${names()[i]}</option>`).join('')}</select></label>
        <label>${t('Profile', '档案')}<select data-pref="profile">${[1,2,3].map(n=>`<option value="${n}"${chosen(n,profile)}>${t('Guitar ', '吉他 ')}${n}</option>`).join('')}</select></label>
        <label>${t('Units','单位')}<select data-pref="unit"><option value="mm"${chosen('mm',unit)}>mm</option><option value="inch"${chosen('inch',unit)}>1/64″</option></select></label>
      </div>
      <div class="gs-steps" role="group" aria-label="${t('Setup steps','调整步骤')}">
        ${stages().map((label,i) => `<button data-step="${i}"${s.stage===i?' aria-current="step"':''}><span>${i+1}</span>${label}</button>`).join('')}
      </div>
      <div class="gs-columns"><div class="panel gs-main">
        <h2 tabindex="-1">${stages()[s.stage]}</h2>
        ${stageContent()}
        <div class="gs-guide" data-guidance aria-live="polite" aria-atomic="true"><strong></strong><p></p><small></small></div>
        ${[2,4].includes(s.stage) ? `<button class="button-secondary" data-op="save">${hasBaseline()?t('Replace baseline','替换基准'):t('Save baseline','保存基准')}</button>` : ''}
        <div class="gs-nav">
          ${s.stage>0 ? `<button class="button-secondary" data-op="prev">${t('Previous','上一步')}</button>`:''}
          <button class="button-primary" data-op="review" hidden>${t('Review neck relief','复查琴颈弧度')}</button>
          <button class="button-primary" data-op="next" hidden>${t('Next','下一步')} · ${stages()[s.stage+1] || ''}</button>
        </div>
      </div>
      <aside class="gs-side">${remarks()}
        <p class="gs-dim">${t('Each profile, tuning, reference pitch and bridge has its own worksheet. Choose a different tuning in Tuner.', '每个档案、调弦、基准音高和琴桥组合都有独立的记录。若需更换调弦，请前往调音器。')}</p>
      </aside></div>
    </section>`;
    $('[data-tuning]').textContent = (unavailable ? t('Manual · six strings','手动 · 六弦') : name) + ' · A4 ' + reference + ' Hz';
    for (const el of container.querySelectorAll('[data-text]')) el.value = s[el.dataset.text];
    refresh();
  }

  function runMic() {
    const status = $('[data-mic-state]');
    const button = $('[data-op="mic"]');
    const use = $('[data-op="use"]');
    const string = Number($('[data-capture-string]').value);
    const reset = () => {
      stop(); use.hidden = true; use.removeAttribute('data-result');
      button.textContent = t('Measure with mic','用麦克风测量');
    };
    if (stopMic) { reset(); status.textContent = ''; return; }
    reset();
    const id = session;
    const openTarget = midiHz(notes[6-string], reference);
    let openHz = null;
    let frames = [];
    status.textContent = t('Waiting for microphone permission…', '正在等待麦克风授权…');
    button.textContent = t('Stop','停止');
    stopMic = startMicrophone({
      onReady() {
        if (id !== session) return;
        status.textContent = t('Play the open string now: ', '现在拨响空弦：') + noteAt(string) + t(' (within ±35¢). Let it ring.', '（±35 音分内）。保持延音。');
      },
      onError(e) {
        if (id !== session) return;
        reset();
        status.textContent = e?.name === 'NotAllowedError' ? t('Microphone blocked. Check browser permissions or enter cents manually.', '麦克风被阻止。请检查浏览器权限或手动输入音分。') :
          t('Mic unavailable. Use HTTPS, check the input or enter cents manually.', '麦克风不可用。请使用 HTTPS、检查输入设备或手动输入音分。');
      },
      onFrame(samples, rate) {
        if (id !== session) return;
        const hz = detectPitch(samples, rate);
        if (!hz || Math.abs(cents(hz, openHz ? openHz * 2 : openTarget)) > (openHz ? 100 : 35)) {
          frames = []; return;
        }
        frames.push(hz);
        if (frames.length > 6) frames.shift();
        if (frames.length !== 6 || cents(Math.max(...frames), Math.min(...frames)) > 5) return;
        const stable = frames.reduce((a,b)=>a+b,0) / frames.length;
        if (!openHz) {
          openHz = stable; frames = [];
          status.textContent = t('Open note captured. Now fret at 12 and pluck again.', '已记录空弦。现在按住第 12 品并再次拨弦。');
          return;
        }
        const error = octaveError(openHz, stable);
        if (error === null) return;
        reset();
        const rounded = +error.toFixed(1);
        status.textContent = t('String ', '第 ') + string + t(' · ', ' 弦 · ') + signed(rounded) + '¢';
        use.dataset.result = String(rounded);
        use.hidden = false;
      }
    });
  }

  function go(stage) {
    if (stage < 0 || stage > 4) return;
    s.stage = stage;
    render();
    $('h2').focus({ preventScroll:true });
    if ($('h2').getBoundingClientRect().top < 40) $('.gs-steps').scrollIntoView({ block:'start' });
  }
  function onClick(event) {
    const target = event.target.closest('button');
    if (!target || !container.contains(target)) return;
    if ('step' in target.dataset) { go(Number(target.dataset.step)); return; }
    switch (target.dataset.op) {
      case 'prev': go(s.stage-1); break;
      case 'next': go(s.stage+1); break;
      case 'review': go(1); break;
      case 'lang': zh = !zh; render(); break;
      case 'clear':
        if (window.confirm(t('Clear this worksheet, its notes and baseline?', '清空当前记录、笔记和基准？'))) {
          s = fresh(); render();
        }
        break;
      case 'save':
        if (!measured() || (hasBaseline() && !window.confirm(t('Replace the saved baseline?', '替换已保存的基准？')))) return;
        s.baseline = Object.fromEntries(points.map(p => [p, mm(p)])); render();
        break;
      case 'mic': runMic(); break;
      case 'use': {
        const n = Number($('[data-capture-string]').value);
        if (offset(target.dataset.result) !== null) {
          s.errors[n] = target.dataset.result; render();
          $('[data-cent="' + n + '"]').focus();
        }
        break;
      }
    }
  }
  function onInput(event) {
    const el = event.target;
    const { point, text, cent } = el.dataset;
    if (point) s.readings[point] = { text:el.value, unit };
    else if (text) s[text] = el.value;
    else if (cent) s.errors[cent] = el.value;
    else return;
    refresh();
  }
  function onChange(event) {
    const el = event.target;
    if ('captureString' in el.dataset) {
      const n = el.value; render(); $('[data-capture-string]').value = n;
    } else if (el.dataset.pref === 'unit') {
      const p = points.find(p => s.readings[p]?.text.trim() && mm(p) === null);
      if (p) {
        el.value = unit;
        go(p === 'relief' ? 1 : 2);
        $('[data-point="' + p + '"]').focus();
        return;
      }
      unit = el.value; render();
    } else if (el.dataset.pref === 'profile') {
      profile = Number(el.value); open();
    } else if (el.dataset.pref === 'bridge') {
      bridge = el.value; open();
    }
  }
  function background() {
    if (document.hidden && stopMic) render();
  }
  // Loading preset metadata must not delay the common standard-tuning worksheet.
  function init() {
    if (disposed) return;
    container.addEventListener('input', onInput);
    container.addEventListener('change', onChange);
    container.addEventListener('click', onClick);
    document.addEventListener('visibilitychange', background);
    open();
  }
  if (tuner.preset && tuner.preset !== 'guitar-standard') {
      const preset = PRESETS?.find(p => p.id === tuner.preset);
      const midi = tuner.preset === 'custom' ? tuner.custom : preset?.notes;
      if ((preset?.group === 'Guitar' || tuner.preset === 'custom') && Array.isArray(midi) && midi.length === 6 && midi.every(n=>Number.isInteger(n) && n>=0 && n<=127)) {
        notes = midi; name = preset?.name || 'Custom';
      } else { unavailable = true; name = String(tuner.preset); }
  }
  init();
  return () => {
    disposed = true;
    stop();
    document.removeEventListener('visibilitychange', background);
    container.removeEventListener('input', onInput);
    container.removeEventListener('change', onChange);
    container.removeEventListener('click', onClick);
  };
}
