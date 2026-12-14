import { cents, detectPitch, midiHz, noteName, rms, startMicrophone } from './audio.js';

// TuningPreset.swift: preserve physical string order, including re-entrant tunings.
export const PRESETS = [
  ["chromatic", "Chromatic", "General", []],
  ["guitar-standard", "Standard E", "Guitar", [40, 45, 50, 55, 59, 64]],
  ["guitar-drop-d", "Drop D", "Guitar", [38, 45, 50, 55, 59, 64]],
  ["guitar-double-drop-d", "Double Drop D", "Guitar", [38, 45, 50, 55, 59, 62]],
  ["guitar-drop-c-sharp", "Drop C♯", "Guitar", [37, 44, 49, 54, 58, 63]],
  ["guitar-drop-c", "Drop C", "Guitar", [36, 43, 48, 53, 57, 62]],
  ["guitar-drop-b", "Drop B", "Guitar", [35, 42, 47, 52, 56, 61]],
  ["guitar-drop-a", "Drop A", "Guitar", [33, 40, 45, 50, 54, 59]],
  ["guitar-open-d", "Open D", "Guitar", [38, 45, 50, 54, 57, 62]],
  ["guitar-open-g", "Open G", "Guitar", [38, 43, 50, 55, 59, 62]],
  ["guitar-open-g-five", "Open G (5-string)", "Guitar", [43, 50, 55, 59, 62]],
  ["guitar-open-e", "Open E", "Guitar", [40, 47, 52, 56, 59, 64]],
  ["guitar-open-a", "Open A", "Guitar", [40, 45, 49, 52, 57, 61]],
  ["guitar-open-c", "Open C", "Guitar", [36, 43, 48, 55, 60, 64]],
  ["guitar-ostrich-d", "Ostrich (D)", "Guitar", [38, 50, 50, 50, 62, 62]],
  ["guitar-open-d-minor", "Open D Minor", "Guitar", [38, 45, 50, 53, 57, 62]],
  ["guitar-open-g-minor", "Open G Minor", "Guitar", [38, 43, 50, 55, 58, 62]],
  ["guitar-modal-g", "Modal G (DGDGCD)", "Guitar", [38, 43, 50, 55, 60, 62]],
  ["guitar-dadgad", "DADGAD", "Guitar", [38, 45, 50, 55, 57, 62]],
  ["guitar-daddad", "DADDAD", "Guitar", [38, 45, 50, 50, 57, 62]],
  ["guitar-all-fourths", "All Fourths", "Guitar", [40, 45, 50, 55, 60, 65]],
  ["guitar-nashville", "Nashville (high-strung)", "Guitar", [52, 57, 62, 55, 59, 64]],
  ["guitar-cgcfce", "CGCFCE", "Guitar", [36, 43, 48, 53, 60, 64]],
  ["guitar-new-standard", "New Standard (CGDAEG)", "Guitar", [36, 43, 50, 57, 64, 67]],
  ["guitar-eb-standard", "E♭ Standard (½ step down)", "Guitar", [39, 44, 49, 54, 58, 63]],
  ["guitar-d-standard", "D Standard (whole step down)", "Guitar", [38, 43, 48, 53, 57, 62]],
  ["guitar-c-standard", "C Standard", "Guitar", [36, 41, 46, 51, 55, 60]],
  ["guitar-baritone-b", "Baritone (B standard)", "Guitar", [35, 40, 45, 50, 54, 59]],
  ["guitar-7-string-b", "7-string B Standard", "Extended range", [35, 40, 45, 50, 55, 59, 64]],
  ["guitar-7-string-drop-a", "7-string Drop A", "Extended range", [33, 40, 45, 50, 55, 59, 64]],
  ["guitar-8-string-f-sharp", "8-string F♯ Standard", "Extended range", [30, 35, 40, 45, 50, 55, 59, 64]],
  ["bass-4", "Bass 4-string", "Bass", [28, 33, 38, 43]],
  ["bass-drop-d", "Bass Drop D", "Bass", [26, 33, 38, 43]],
  ["bass-5", "Bass 5-string", "Bass", [23, 28, 33, 38, 43]],
  ["bass-6", "Bass 6-string", "Bass", [23, 28, 33, 38, 43, 48]],
  ["ukulele-c", "Ukulele C (re-entrant)", "Ukulele", [67, 60, 64, 69]],
  ["ukulele-low-g", "Ukulele Low G", "Ukulele", [55, 60, 64, 69]],
  ["ukulele-baritone", "Baritone Ukulele (DGBE)", "Ukulele", [50, 55, 59, 64]],
  ["mandolin-gdae", "Mandolin (GDAE)", "Other", [55, 62, 69, 76]],
  ["banjo-open-g", "5-string Banjo (Open G)", "Other", [67, 50, 55, 59, 62]],
  ["lap-steel-c6", "Lap Steel C6", "Other", [48, 52, 55, 57, 60, 64]],
  ["tenor-guitar-cgda", "Tenor Guitar (CGDA)", "Other", [48, 55, 62, 69]],
].map(([id, name, group, notes]) => ({id, name, group, notes}));

const key = 'gt.tuner.v1';
const clamp = (x, min, max) => Math.min(max, Math.max(min, x));
const customId = 'custom';
const initial = PRESETS.find(p => p.id === 'guitar-standard');
const svg = (path) => `<svg aria-hidden="true" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.8">${path}</svg>`;
const micIcon = svg('<rect x="9" y="2" width="6" height="13" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v4M9 22h6"/>');
const stopIcon = svg('<rect x="5" y="5" width="14" height="14" rx="2" fill="currentColor" stroke="none"/>');
const signalIcon = svg('<path d="M2 11v2M6 7v10M10 3v18M14 8v8M18 5v14M22 10v4"/>');
const toneIcon = svg('<path d="M3 9h4l5-4v14l-5-4H3zM16 9q3 3 0 6M19 5q7 7 0 14"/>');

export function tunerPreferences() {
  let data;
  try { data = JSON.parse(localStorage.getItem(key)); } catch { /* memory only */ }
  const value = (k, min, max, fallback) =>
    Number.isInteger(data?.[k]) ? clamp(data[k], min, max) : fallback;
  const custom = Array.isArray(data?.custom) && data.custom.length === 6 &&
    data.custom.every(n => Number.isInteger(n) && n >= 23 && n <= 76)
    ? data.custom : [...initial.notes];
  return {
    preset: data?.preset === customId || PRESETS.some(p => p.id === data?.preset)
      ? data.preset : initial.id,
    capo: value('capo', 0, 12, 0), reference: value('reference', 415, 466, 440),
    tolerance: value('tolerance', 1, 25, 3), mode: 'microphone', custom,
    favourites: PRESETS.filter(p => Array.isArray(data?.favourites) && data.favourites.includes(p.id)).map(p => p.id)
  };
}

// Never call a note several semitones away “flat” or “sharp” for another string.
// Auto matching does not collapse octaves. A lock keeps its physical string index.
export function matchPitch(hz, notes, locked, reference) {
  const played = Math.round(69 + 12 * Math.log2(hz / reference));
  const nearest = notes.reduce((i, n, j) =>
    Math.abs(cents(hz, midiHz(n, reference))) < Math.abs(cents(hz, midiHz(notes[i], reference))) ? j : i, 0);
  const index = notes.length ? locked ?? nearest : null;
  const target = notes[index] ?? played;
  const delta = cents(hz, midiHz(target, reference));
  const distant = Math.abs(delta) > 110;
  return { played, target, index, distant, delta };
}

function drawDial() {
  const point = (angle, r) => {
    const t = angle * Math.PI / 180;
    return [180 + r * Math.sin(t), 173 - r * Math.cos(t)];
  };
  const ticks = [];
  for (let i = -50; i <= 50; i += 5) {
    const angle = i * 2.4, major = i % 10 === 0;
    const [x1,y1] = point(angle, 149), [x2,y2] = point(angle, major ? 136 : 142);
    ticks.push(`<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke-width="${major ? 1.8 : 1}" opacity="${major ? .7 : .34}"/>`);
    if (major) {
      const [x,y] = point(angle, 122);
      ticks.push(`<text x="${x}" y="${y + 4}" fill="currentColor" stroke="none" text-anchor="middle">${Math.abs(i)}</text>`);
    }
  }
  return `<svg aria-hidden="true" viewBox="0 0 360 287" class="tn-gauge">
    <path d="M41.436 253 A160 160 0 1 1 318.564 253" pathLength="240" fill="none" stroke="currentColor" stroke-opacity=".10" stroke-width="11" stroke-linecap="round"/>
    <path data-tuner="window" d="M41.436 253 A160 160 0 1 1 318.564 253" pathLength="240" fill="none" stroke="currentColor" stroke-opacity=".44" stroke-width="11"/>
    <g stroke="currentColor">${ticks.join('')}</g>
    <g data-tuner="needle"><path fill="currentColor" d="M180 24l8 42a8.2 8.2 0 1 1-16 0z"/></g>
  </svg>`;
}

export function mount(container) {
  const config = tunerPreferences();
  let locked = null, inputState = 'off', disposeInput, tone, playingMidi, toneTimer, destroyed = false;
  let hz = null, freshAt = 0, lastAnnouncement = '', lastSpeak = 0;
  const preset = () => PRESETS.find(p => p.id === config.preset) ??
    {name:'Custom', notes:config.custom, id:customId};
  const targets = () => preset().notes.map(n => n + config.capo);
  const save = () => { try { localStorage.setItem(key, JSON.stringify(config)); } catch { /* memory only */ } };
  container.innerHTML = `
    <section class="tn" aria-label="Tuner">
      <div class="tn-header">
        <div><h1>Tuner</h1><div class="muted tn-sub">Microphone · On-device audio</div></div>
        <div class="tn-actions">
          <span class="tn-status" data-tuner="status" role="status">Mic off</span>
          <button type="button" class="button-secondary" data-tuner="details" aria-expanded="false" aria-controls="tn-detail-box" aria-label="Signal details">${signalIcon}<span>Signal details</span></button>
        </div>
      </div>
      <div class="tn-main">
        <div class="tn-left">
          <div class="tn-dial">
            ${drawDial()}
            <div class="tn-readout" aria-hidden="true">
              <div data-tuner="note"></div>
              <div data-tuner="direction"></div>
              <div data-tuner="dev"></div>
              <div data-tuner="frequency"></div>
            </div>
            <span class="tn-sr" data-tuner="spoken" role="status" aria-atomic="true"></span>
          </div>
          <button type="button" class="tn-listen button-primary" data-tuner="mic"></button>
          <p data-tuner="error" role="alert" hidden></p>
          <section class="panel tn-targets">
            <div class="tn-label"><span class="eyebrow">Target</span><span data-tuner="target-name"></span></div>
            <div data-tuner="strings" role="group" aria-label="Lock to a string"></div>
            <button class="tn-tone button-secondary" data-tuner="tone" type="button"></button>
          </section>
        </div>
        <div class="tn-right">
          <section class="panel tn-detail" id="tn-detail-box" hidden>
            <div class="tn-label"><span class="eyebrow">Input level</span><span data-tuner="level">— dBFS</span></div>
            <meter min="-100" max="0" value="-100" data-tuner="meter" aria-label="Signal in dBFS"></meter>
            <canvas width="600" height="122" data-tuner="spectrum" aria-label="Frequency spectrum"></canvas>
            <div class="tn-label"><span>0 Hz</span><span>2 kHz</span></div>
          </section>
          <section class="panel tn-settings">
            <div>
              <div class="tn-label"><label class="eyebrow" for="tn-preset">Tuning</label><button type="button" data-tuner="favourite" aria-label="Favourite tuning"></button></div>
              <select id="tn-preset" data-tuner="preset"></select>
              <div class="muted tn-summary" data-tuner="summary"></div>
              <div data-tuner="custom" hidden></div>
            </div>
            <div class="tn-range">
              <label class="tn-label" for="tn-reference"><span class="eyebrow">Reference pitch</span><output data-tuner="ref-label"></output></label>
              <input type="range" id="tn-reference" min="415" max="466" step="1" data-tuner="reference">
            </div>
            <div class="tn-range">
              <label class="tn-label" for="tn-tolerance"><span class="eyebrow">In-tune window</span><output data-tuner="tol-label"></output></label>
              <input type="range" id="tn-tolerance" min="1" max="25" step="1" data-tuner="tolerance">
            </div>
            <div class="tn-capo">
              <label class="eyebrow" for="tn-capo">Capo</label>
              <select id="tn-capo" data-tuner="capo">${Array.from({length:13}, (_,i) => `<option value="${i}">${i ? 'Fret ' + i : 'No capo'}</option>`).join('')}</select>
            </div>
            <p class="muted tn-guidance" data-tuner="guide"></p>
          </section>
        </div>
      </div>
    </section>`;
  const ui = Object.fromEntries([...container.querySelectorAll('[data-tuner]')].map(el => [el.dataset.tuner, el]));
  const details = container.querySelector('#tn-detail-box');
  const listeners = new AbortController();
  const on = (element, event, callback) => element.addEventListener(event, callback, {signal:listeners.signal});
  const setText = (el, value) => { if (el.textContent !== value) el.textContent = value; };
  const opts = (list) => list.map(p => `<option value="${p.id}">${p.name}</option>`).join('');
  function catalogue() {
    const groups = [...new Set(PRESETS.map(p => p.group))];
    const favs = PRESETS.filter(p => config.favourites.includes(p.id));
    ui.preset.innerHTML = (favs.length ? `<optgroup label="Favourites">${opts(favs)}</optgroup>` : '') +
      groups.map(group => `<optgroup label="${group}">${opts(PRESETS.filter(p => p.group === group))}</optgroup>`).join('') +
      '<option value="custom">Custom · 6 strings</option>';
    ui.preset.value = config.preset;
  }
  function customEditors() {
    ui.custom.hidden = config.preset !== customId;
    if (ui.custom.hidden) return;
    const notes = Array.from({length:54}, (_,i) => `<option value="${23 + i}">${noteName(23+i)}</option>`).join('');
    ui.custom.innerHTML = config.custom.map((n,i) => `<label><span>String ${6-i}</span><select data-string="${i}">${notes}</select></label>`).join('');
    [...ui.custom.querySelectorAll('select')].forEach((el,i) => { el.value = config.custom[i]; });
  }
  function toneTarget() {
    if (tone) return playingMidi;
    const strings = targets();
    if (locked !== null) return strings[locked];
    if (hz != null) {
      const target = matchPitch(hz,strings,locked,config.reference);
      if (!target.distant) return target.target;
    }
    return strings[0] ?? 69;
  }
  function toneButton() {
    const label = tone ? 'Stop tone' : 'Play ' + noteName(toneTarget()) + ' reference';
    if (ui.tone.textContent !== label) ui.tone.innerHTML = (tone ? stopIcon : toneIcon) + label;
  }
  function targetControls() {
    const active = preset(), notes = targets();
    ui.capo.disabled = !notes.length;
    ui.capo.value = notes.length ? config.capo : 0;
    ui.favourite.hidden = config.preset === customId;
    const favourite = config.favourites.includes(config.preset);
    ui.favourite.setAttribute('aria-pressed', String(favourite));
    ui.favourite.textContent = favourite ? '★' : '☆';
    ui.favourite.title = favourite ? 'Remove favourite' : 'Add favourite';
    ui.summary.textContent = notes.length ? notes.map(noteName).join(' · ') : 'Nearest semitone';
    ui['target-name'].textContent = active.name + (notes.length && config.capo ? ' · Capo ' + config.capo : '');
    ui.strings.innerHTML = `<button type="button" data-id="-1" aria-pressed="${locked === null}">Auto<small>${notes.length ? 'any string' : 'any note'}</small></button>` +
      notes.map((n,i) => `<button type="button" data-id="${i}" aria-pressed="${locked === i}" aria-label="String ${notes.length - i}, ${noteName(n)}, ${midiHz(n,config.reference).toFixed(1)} Hz">${noteName(n)}<small>${midiHz(n,config.reference).toFixed(1)} Hz</small></button>`).join('');
    ui.reference.value = config.reference;
    ui.tolerance.value = config.tolerance;
    ui['ref-label'].textContent = 'A4 = ' + config.reference + ' Hz';
    ui['tol-label'].textContent = '±' + config.tolerance + ' ¢';
    ui.reference.setAttribute('aria-valuetext',config.reference + ' hertz');
    ui.tolerance.setAttribute('aria-valuetext',config.tolerance + ' cents');
    const width = config.tolerance * 4.8;
    ui.window.setAttribute('stroke-dasharray', '0 ' + (120 - width/2) + ' ' + width + ' 240');
    ui.guide.textContent = !notes.length ? 'Chromatic mode follows the closest note.' :
      locked === null ? 'Pluck one string at a time. Select a note below the dial to lock the target.' :
      'Locked to string ' + (notes.length - locked) + '. Select Auto to follow the nearest string.';
    display();
  }
  function display(held = false) {
    const notes = targets();
    const result = hz ? matchPitch(hz,notes,locked,config.reference) : null;
    const wanted = result ? (result.distant ? result.played : result.target) : toneTarget();
    const name = noteName(wanted);
    const delta = result && !result.distant ? result.delta : null;
    const direction = result?.distant ? (locked !== null ? 'Target: ' + noteName(result.target) : 'No close string')
      : held ? 'Held' : delta != null ? (Math.abs(delta) <= config.tolerance ? 'In tune' : delta > 0 ? 'Tune down' : 'Tune up')
      : inputState === 'live' ? 'Pluck a string' : inputState === 'pending' ? 'Allow microphone' : tone ? 'Reference tone' : 'Reference';
    const deviation = delta == null ? '— ¢' : (delta < -.05 ? '−' : delta > .05 ? '+' : '') + Math.abs(delta).toFixed(1) + ' ¢';
    const frequency = hz ?? midiHz(wanted,config.reference);
    setText(ui.note, name);
    setText(ui.direction,direction);
    setText(ui.dev,deviation);
    setText(ui.frequency,frequency.toFixed(2) + ' Hz');
    ui.needle.style.opacity = delta == null ? '0' : held ? '.45' : '1';
    ui.needle.style.transform = 'rotate(' + clamp(delta ?? 0,-50,50) * 2.4 + 'deg)';
    for (const button of ui.strings.children) {
      button.classList.toggle('tn-close', !!result && !result.distant && result.index !== null && +button.dataset.id === result.index);
    }
    const spoken = name + ', ' + direction;
    if (spoken !== lastAnnouncement && (!result || performance.now() - lastSpeak >= 700)) {
      lastAnnouncement = spoken;
      lastSpeak = performance.now();
      setText(ui.spoken, spoken + (delta == null ? '' : ', ' + Math.round(delta) + ' cents'));
    }
    toneButton();
  }
  function micButton() {
    const state = inputState;
    ui.mic.innerHTML = state === 'off' ? micIcon + 'Start listening' : stopIcon + (state === 'pending' ? 'Cancel' : 'Stop listening');
    ui.status.textContent = state === 'off' ? 'Mic off' : state === 'pending' ? 'Waiting' : 'Listening';
    ui.status.dataset.state = state;
    display();
  }
  function error(message) {
    ui.error.hidden = !message;
    ui.error.textContent = message;
  }
  function endTone() {
    clearTimeout(toneTimer);
    if (tone) {
      const previous = tone;
      tone = null;
      previous.close().catch(() => {});
    }
    if (!destroyed) display();
  }
  function endInput() {
    disposeInput?.();
    disposeInput = null;
    hz = null;
    inputState = 'off';
    if (destroyed) return;
    ui.meter.value = -100;
    ui.level.textContent = '— dBFS';
    ui.spectrum.getContext('2d')?.clearRect(0,0,ui.spectrum.width,ui.spectrum.height);
    micButton();
  }
  let spectrum;
  function analyse(samples, rate, analyser) {
    if (!details.hidden) {
      const level = clamp(20 * Math.log10(rms(samples) || 1e-6),-100,0);
      ui.level.textContent = level.toFixed(1) + ' dBFS';
      ui.meter.value = level;
      const canvas = ui.spectrum, ctx = canvas.getContext('2d');
      const bins = Math.min(analyser.frequencyBinCount, Math.ceil(2000 * analyser.fftSize / rate));
      if (spectrum?.length !== bins) spectrum = new Uint8Array(bins);
      analyser.getByteFrequencyData(spectrum);
      ctx.clearRect(0,0,canvas.width,canvas.height);
      ctx.fillStyle = getComputedStyle(canvas).color;
      const width = canvas.width / bins;
      for (let i = 0; i < bins; i++) {
        const bar = spectrum[i] / 255 * canvas.height;
        ctx.fillRect(width * i,canvas.height - bar,width,bar);
      }
    }
    let measured = detectPitch(samples,rate);
    const now = performance.now();
    if (!measured && hz && now - freshAt < 280) { display(true); return; }
    if (measured) {
      if (hz && Math.abs(cents(measured,hz)) < 20) measured = .58 * hz + .42 * measured;
      freshAt = now;
    }
    hz = measured;
    display();
  }
  on(ui.mic,'click', () => {
    if (inputState !== 'off') { endInput(); return; }
    error('');
    endTone();
    inputState = 'pending';
    micButton();
    disposeInput = startMicrophone({
      onReady() { inputState = 'live'; micButton(); },
      onFrame: analyse,
      onError(e) {
        endInput();
        error(e.name === 'NotAllowedError' ? 'Microphone access is blocked. Allow it in your browser’s site settings, then try again.' :
          e.name === 'NotFoundError' ? 'No microphone found. Connect an input and try again.' :
          e.message || 'Could not start the microphone. Please try again.');
      }
    });
  });
  on(ui.tone,'click', async () => {
    if (tone) { endTone(); return; }
    const target = toneTarget();
    if (inputState !== 'off') endInput();
    error('');
    const Context = window.AudioContext || window.webkitAudioContext;
    if (!Context) { error('This browser does not support Web Audio.'); return; }
    let ctx;
    try {
      ctx = tone = new Context();
      playingMidi = target;
      toneButton();
      await ctx.resume();
      if (ctx !== tone || destroyed) return;
      const node = ctx.createOscillator(), gain = ctx.createGain(), t = ctx.currentTime;
      node.frequency.value = midiHz(target,config.reference);
      node.type = 'triangle';
      gain.gain.setValueAtTime(.001,t);
      gain.gain.exponentialRampToValueAtTime(.17,t + .025);
      gain.gain.exponentialRampToValueAtTime(.001,t + 1.7);
      node.connect(gain).connect(ctx.destination);
      node.start(t); node.stop(t + 1.75);
      toneTimer = setTimeout(endTone,1800);
      display();
    } catch {
      if ((!ctx || ctx === tone) && !destroyed) { endTone(); error('Could not play the reference tone.'); }
    }
  });
  on(ui.details,'click', () => {
    details.hidden = !details.hidden;
    ui.details.setAttribute('aria-expanded',String(!details.hidden));
    if (!details.hidden && window.matchMedia('(max-width: 760px)').matches) details.scrollIntoView({block:'nearest'});
  });
  on(ui.favourite,'click', () => {
    const id = config.preset;
    config.favourites = config.favourites.includes(id) ? config.favourites.filter(x => x !== id) : [...config.favourites,id];
    catalogue(); targetControls(); save();
  });
  on(ui.preset,'change', () => {
    endTone(); config.preset = ui.preset.value; locked = null;
    customEditors(); targetControls(); save();
  });
  on(ui.custom,'change', e => {
    if (e.target.dataset.string == null) return;
    endTone(); config.custom[+e.target.dataset.string] = +e.target.value;
    targetControls(); save();
  });
  on(ui.strings,'click', e => {
    const button = e.target.closest('[data-id]');
    if (!button) return;
    endTone();
    const id = +button.dataset.id;
    locked = id < 0 ? null : id;
    targetControls();
    ui.strings.querySelector('[data-id="' + id + '"]').focus({preventScroll:true});
  });
  for (const field of ['reference','tolerance','capo']) {
    on(ui[field], 'input', () => { endTone(); config[field] = +ui[field].value; targetControls(); save(); });
  }
  const silence = () => { endInput(); endTone(); };
  on(document, 'visibilitychange', () => { if (document.hidden) silence(); });
  on(window, 'pagehide', silence);
  catalogue(); customEditors(); targetControls(); micButton();
  return () => { destroyed = true; listeners.abort(); silence(); };
}
