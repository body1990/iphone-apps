// What the real pages need from the app: a PIN, all numbers (also without a connection), the places behind the bar, the sync, the renewal, printing.
const m = document.getElementById('m'), off = document.getElementById('off'), place = () => location.hash.replace(/^#\/?/, '').split('/')[0], clock = t => new Date(t * 1000).toLocaleString('en-GB');
const el = (tag, o = {}, ...c) => { const e = Object.assign(document.createElement(tag), o); e.append(...c); return e; };
const api = async (path, body) => {
  const r = await fetch(path, body === undefined ? {} : { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-MH': '1' }, body: JSON.stringify(body) }), j = await r.json();
  if (!r.ok) throw new Error(j.error || 'No answer'); return j;
};
let all = null, sync = null, timer; const NAMES = { '': 'Overview', heart: 'Heart', sleep: 'Sleep', activity: 'Activity', meds: 'Medicines', more: 'More' };

const PAGES = {
  '': () => [el('h1', {}, 'Overview'), el('p', {}, 'health score'), el('p', { className: 'big' }, String(all.score))],
  heart: () => [el('h1', {}, 'Heart'), el('p', {}, `${all.rest} beats a minute at rest`)],
  sleep: () => [el('h1', {}, 'Sleep'), el('p', {}, `${all.sleep} hours a night`)],
  activity: () => [el('h1', {}, 'Activity'), el('p', {}, `${all.steps} steps a day`)],
  more: () => [el('h1', {}, 'More'), el('a', { href: '#/sync' }, 'iPhone sync'), el('a', { href: '#/report' }, 'Doctor report')],
  meds: () => { const a = window.MHApp?.state || {}; return [el('h1', {}, 'Medicines'), el('p', {}, a.notes ? `Reminders set: ${a.pills}` : 'Reminders are off'), !a.notes && el('button', { type: 'button', onclick: () => MHApp.call({ do: 'pills', on: true }) }, 'Turn on reminders')]; },
  report: () => [el('h1', {}, 'Doctor report'), el('p', {}, `Score ${all.score}, ${all.steps} steps a day.`), el('button', { type: 'button', onclick: () => print() }, 'Print or save as PDF')],
  sync: () => {
    const a = window.MHApp?.state || {}, line = a.running ? `Reading ${a.doing || '…'}, ${a.done} of ${a.total}, ${a.n} values` : sync?.synced ? `Connected. Last sync ${clock(sync.synced)}` : 'Ready';
    return [el('h1', {}, 'iPhone sync'), a.error && el('p', { className: 'bad' }, 'The last sync did not finish.'), a.error && el('p', {}, a.error), el('p', {}, line),
      el('button', { type: 'button', disabled: !!a.running, onclick: () => MHApp.call({ do: 'sync' }) }, a.running ? 'Syncing…' : 'Sync now'), el('h2', {}, 'This app'), el('p', {}, `Syncs in the background: ${a.bg || 'not known'}`), el('p', {}, `Works until ${a.until ? clock(a.until) : 'not known'}`)];
  },
};
function draw() {
  if (!all) return; const lost = window.MHApp?.state?.offline;
  off.hidden = !lost; off.textContent = lost ? `No connection to the Pi. These values are from ${clock(lost)}.` : '';
  m.replaceChildren(...(PAGES[place()] || PAGES[''])().filter(Boolean), el('nav', {}, ...Object.entries(NAMES).map(([k, t]) => el('a', { href: '#/' + k }, 'Go to ' + t))));
}
const look = async () => { clearTimeout(timer); if (place() !== 'sync') return; try { sync = await api('/api/sync'); draw(); } catch { /* the line on top says it */ } timer = setTimeout(look, 3000); };
const load = async () => { all = await api('/api/all?mode=real'); draw(); look(); };

async function start() {
  try {
    if ((await api('/api/me')).in) return await load();
    const pin = el('input', { type: 'password', inputMode: 'numeric', name: 'pin', autocomplete: 'current-password', ariaLabel: 'PIN' }), wrong = el('p', { className: 'bad' });
    m.replaceChildren(el('form', { onsubmit: async e => { e.preventDefault(); try { await api('/api/login', { pin: pin.value }); await start(); } catch (x) { wrong.textContent = x.message; } } }, el('h1', {}, 'Your PIN'), pin, el('button', { type: 'submit' }, 'Open'), wrong));
  } catch (e) { m.replaceChildren(el('h1', {}, 'No connection'), el('p', {}, e.message), el('button', { type: 'button', onclick: start }, 'Try again')); }
}
addEventListener('hashchange', () => { draw(); look(); scrollTo(0, 0); }); addEventListener('mh-app', draw); addEventListener('mh-new', () => all && load().catch(() => {}));
start();
