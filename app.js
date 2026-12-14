// Keep route names and imports explicit: never use the URL as a module path.
const tools = {
  tuner: { title: 'Tuner', load: () => import('./tuner.js') },
  chords: { title: 'Chords', load: () => import('./chords.js') },
  practice: { title: 'Practice', load: () => import('./practice.js') },
  setup: { title: 'Guitar Setup', load: () => import('./setup.js') }
};
const workspace = document.querySelector('#workspace');
const links = [...document.querySelectorAll('.shell-nav a')];
const settings = document.querySelector('.shell-dialog');
const scheme = matchMedia('(prefers-color-scheme: dark)');
const appearance = document.querySelectorAll('input[name="theme"]');
const themeKey = 'guitar-toolkit.web.appearance';
let theme = 'dark';
try {
  const saved = localStorage.getItem(themeKey);
  if (['dark', 'system', 'light'].includes(saved)) theme = saved;
} catch { /* Storage can be disabled by the browser. */ }

function showTheme() {
  const actual = theme === 'system' ? (scheme.matches ? 'dark' : 'light') : theme;
  document.documentElement.dataset.theme = actual;
  document.querySelector('meta[name="theme-color"]').content = actual === 'dark' ? '#131313' : '#f6f6f6';
  appearance.forEach(input => { input.checked = input.value === theme; });
}
showTheme();
scheme.addEventListener('change', showTheme);
appearance.forEach(input => input.addEventListener('change', () => {
  theme = input.value;
  showTheme();
  try { localStorage.setItem(themeKey, theme); } catch { /* Keep this session's choice. */ }
}));

document.querySelectorAll('[data-settings]').forEach(button =>
  button.addEventListener('click', () => settings.showModal()));
settings.addEventListener('click', event => {
  if (event.target !== settings) return;
  const { left, top, right, bottom } = settings.getBoundingClientRect();
  if (event.clientX < left || event.clientX > right || event.clientY < top || event.clientY > bottom) settings.close();
});
document.querySelector('.skip-link').addEventListener('click', event => {
  event.preventDefault();
  workspace.focus();
});

let dispose, current;
function unmount() {
  current = undefined;
  try { dispose?.(); }
  catch (error) { console.error('Could not close tool', error); }
  dispose = undefined;
  workspace.replaceChildren();
}

async function openRoute(moveFocus = true) {
  const hash = location.hash.slice(1);
  const id = Object.hasOwn(tools, hash) ? hash : 'tuner';
  if (current?.dataset.tool === id) return;
  const route = tools[id];
  unmount();
  settings.close();
  const view = document.createElement('div');
  view.className = 'tool-view';
  view.dataset.tool = id;
  current = view;
  for (const link of links) {
    if (link.hash === '#' + id) link.setAttribute('aria-current', 'page');
    else link.removeAttribute('aria-current');
  }
  document.title = route.title + ' · Guitar Toolkit';
  workspace.setAttribute('aria-label', route.title);
  workspace.setAttribute('aria-busy', 'true');
  workspace.append(view);
  if (moveFocus) workspace.focus({ preventScroll: true });
  window.scrollTo(0, 0);
  const loading = setTimeout(() => {
    if (current === view) view.textContent = 'Opening ' + route.title + '…';
  }, 240);
  try {
    const { mount } = await route.load();
    if (current !== view) return;
    view.replaceChildren();
    const cleanup = mount(view);
    if (typeof cleanup === 'function') dispose = cleanup;
  } catch (error) {
    if (current !== view) return;
    console.error('Could not open ' + route.title, error);
    view.innerHTML = '<section class="shell-error panel" role="alert"><h1></h1><p>Check your connection, then reload to try again.</p><button class="button-primary" type="button">Reload</button></section>';
    view.querySelector('h1').textContent = 'Couldn’t open ' + route.title;
    view.querySelector('button').addEventListener('click', () => location.reload());
  } finally {
    clearTimeout(loading);
    if (current === view) workspace.removeAttribute('aria-busy');
  }
}

document.addEventListener('keydown', event => {
  if (event.defaultPrevented || event.repeat || event.isComposing || settings.open) return;
  if (!event.altKey || event.ctrlKey || event.shiftKey || event.metaKey) return;
  if (event.target.closest('input,select,textarea,[contenteditable]')) return;
  const key = ['Digit1', 'Digit2', 'Digit3', 'Digit4'].indexOf(event.code);
  if (key >= 0) {
    event.preventDefault();
    links[key].click();
  } else if (event.code === 'Comma') {
    event.preventDefault();
    settings.showModal();
  }
});
window.addEventListener('hashchange', () => openRoute());
window.addEventListener('pagehide', unmount);
// pagehide also fires on back-forward cache entry. Restore the route, not a live mic.
window.addEventListener('pageshow', event => { if (event.persisted) openRoute(false); });
openRoute(false);
