const o = document.getElementById('o'), say = (n, ok, more = '') => { const l = document.createElement('li'); l.className = ok ? 'ok' : 'bad'; l.textContent = `${n} ${ok ? 'works' : 'FAILS'} ${more}`; o.append(l); };
const go = t => { document.body.dataset.tab = t; document.getElementById('h').textContent = t; history.replaceState(null, '', '#' + t); document.querySelectorAll('#bbar button').forEach(b => b.classList.toggle('on', b.dataset.go === t)); };
document.getElementById('bbar').onclick = e => { const t = e.target.closest('[data-go]')?.dataset.go; if (t === 'more') document.getElementById('h').textContent = 'more is open'; else if (t) go(t); };
document.getElementById('wid').onclick = () => MHApp.call({ do: 'widgets' });
document.querySelectorAll('[data-do]').forEach(b => { b.onclick = async () => { const ok = await MHApp.call({ do: b.dataset.do, text: 'Nothing to do.', lang: 'en', tap: true }); say(b.textContent, ok === true); }; });
// a link from a widget: the page says where it was sent
const sent = () => { const k = location.hash.split('/')[1]; if (k && location.hash.startsWith('#slide/')) { document.getElementById('h').textContent = 'plan ' + decodeURIComponent(k); return; } if (k) { go('mkt'); document.getElementById('h').textContent = 'coin ' + decodeURIComponent(k); } };
addEventListener('hashchange', sent); sent();
document.getElementById('full').onclick = () => document.body.classList.toggle('mkchart');
document.getElementById('file').onclick = () => { const c = document.createElement('canvas'); c.width = c.height = 40; c.getContext('2d').fillRect(0, 0, 40, 40); c.toBlob(b => { const a = document.createElement('a'); a.href = URL.createObjectURL(b); a.download = 'chart.png'; a.click(); }); };
const ws = (n, url, sub) => { let done = false; const end = (ok, m) => { if (!done) { done = true; say(n, ok, m); } }; try { const w = new WebSocket(url); w.onopen = () => w.send(sub); w.onmessage = e => { if (e.data.includes('last') || e.data.includes('"c"')) { end(true); w.close(); } }; w.onerror = () => end(false, 'error'); setTimeout(() => end(false, 'nothing came'), 20000); } catch (e) { end(false, String(e)); } };
(async () => {
  say('Inline script', window.inlineRan === true);
  let r = await fetch('/api/hello', { cache: 'no-store' }); say('Password', r.ok && (await r.json()).ok === 1);
  r = await fetch('/api/echo', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-BTC': '1' }, body: JSON.stringify({ t: 'ä€ Bitcoin' }) }); const j = await r.json(); say('Sending', r.ok && j.x === '1' && j.body.t === 'ä€ Bitcoin');
  r = await fetch('/api/unlock', { method: 'POST', body: '{}' }); r = await fetch('/api/locked'); say('Portfolio lock', r.ok, r.status);
  r = await fetch('/api/missing'); say('Error answers', r.status === 404);
  try { const a = new AbortController(); setTimeout(() => a.abort(), 200); await fetch('/api/slow', { signal: a.signal }); say('Stopping', false); } catch (e) { say('Stopping', e.name === 'AbortError', e.name); }
  const t0 = performance.now(); await Promise.all(Array.from({ length: 30 }, () => fetch('/api/hello').then(r => r.json()))); const ms = performance.now() - t0; say('Thirty at once', ms < 4000, Math.round(ms) + ' ms');
  localStorage.setItem('n', (+localStorage.getItem('n') || 0) + 1); say('Memory', true, 'visit ' + localStorage.getItem('n'));
  ws('Bitget live', 'wss://ws.bitget.com/v2/ws/public', JSON.stringify({ op: 'subscribe', args: [{ instType: 'SPOT', channel: 'ticker', instId: 'BTCUSDT' }] }));
  ws('Binance live', 'wss://data-stream.binance.vision/stream', JSON.stringify({ method: 'SUBSCRIBE', params: ['btcusdt@miniTicker'], id: 1 }));
})();
