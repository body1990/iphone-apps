"""A pretend BTC Terminal: asks for name and password, has a lock for the portfolio, and a newer set of pages.
python3 mock.py <host> <port> <www>"""
import base64, json, pathlib, sys, time, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
WWW, OK = pathlib.Path(sys.argv[3]), 'Basic ' + base64.b64encode(b'test:test-pass-123').decode()
WID = json.loads((WWW.parent / 'widget.json').read_text())
NOW = json.loads((WWW.parent / 'now.json').read_text()); GAP = int(time.time()) - NOW['at']          # as if it were from now
for b in NOW['bars']: b[0] += GAP
NOW['at'] += GAP; NOW['live'][0]['t'] += GAP
NIGHT = {'on': True, 'day': False, 'odds': NOW['night']['odds'], 'canPush': True, 'auto': 0, 'phone': 0, 'test': None, 'crash': True}; RING = []
LOOK = {'ground': 'black', 'colors': 'green', 'order': 'mine'}
MORE = {f'x{i}.js': b'//' for i in range(12)}


class S(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): print(self.command, self.path, a[1] if len(a) > 1 else '', flush=True)
    def out(self, code, d, kind='application/json', **h):
        b = d if isinstance(d, bytes) else json.dumps(d).encode()
        self.send_response(code); self.send_header('Content-Type', kind); self.send_header('Content-Length', str(len(b)))
        for k, v in h.items(): self.send_header(k.replace('_', '-'), v)
        self.end_headers(); self.wfile.write(b)
    def door(self):
        if self.headers.get('Authorization') in (OK, 'Bearer test-key'): return True
        time.sleep(.2); self.out(401, b'login required\n', 'text/plain', WWW_Authenticate='Basic realm="BTC Forecast Terminal"')
    def do_GET(self):
        p = self.path.split('?')[0]
        if p == '/healthz': return self.out(200, b'ok', 'text/plain')
        if not self.door(): return
        if p == '/api/hello': return self.out(200, {'ok': 1})
        if p == '/api/status': return self.out(200, {'version': '9.9.9', 'build': 'v9.9.9-0123456789ab'})
        if p == '/api/now': NOW['night']['on'] = NIGHT['on']; return self.out(200, NOW)
        if p == '/api/night': return self.out(200, NIGHT)
        if p == '/api/night/now':
            r = next((r for r in RING if not r.get('heard') and not r.get('done')), None)
            if 'how=auto' in self.path: NIGHT['auto'] = int(time.time())
            return self.out(200, {'at': int(time.time()), 'ring': r, 'live': NOW['live']})
        if p == '/api/widget':
            q = urllib.parse.parse_qs(self.path.partition('?')[2]); a = dict(WID.get(q.get('what', [''])[0]) or {}, look=LOOK)
            if q.get('sec'): a['rows'] = [r for r in a['rows'] if r['g'].upper() == q['sec'][0]]; a['title'] = q['sec'][0].title()
            return self.out(200, a)
        if p == '/api/mkt/search': return self.out(200, WID['search'])
        if p == '/api/locked': return self.out(200, {'ok': 1}) if 'btcpf=123.abc' in self.headers.get('Cookie', '') else self.out(423, {'error': 'locked'})
        if p == '/api/slow': time.sleep(5); return self.out(200, {})
        if p == '/':
            t = (WWW / 'index.html').read_text().replace('>home</h1>', '>home, new pages</h1>').replace('"t.js"', '"t.js?v=v9.9.9-0123456789ab"').replace('</body>', ''.join(f'<script defer src="{n}?v=v9.9.9-0123456789ab"></script>' for n in MORE) + '</body>')
            return self.out(200, t.encode(), 'text/html; charset=utf-8')
        n = p[1:]
        if n in MORE: return self.out(200, MORE[n], 'text/javascript')
        if (WWW / n).is_file() and '/' not in n: return self.out(200, (WWW / n).read_bytes(), 'text/plain')
        self.out(404, {'error': 'not found'})
    def do_POST(self):
        b = self.rfile.read(int(self.headers.get('Content-Length') or 0))
        if not self.door(): return
        if self.headers.get('X-BTC') != '1': return self.out(403, {'error': 'not allowed'})
        if self.path == '/api/night':
            m = json.loads(b); print('NIGHT', m, flush=True)
            if 'on' in m: NIGHT['on'] = m['on']
            if m.get('test'): NIGHT['test'] = {'id': 'r%d' % len(RING), 'kind': 'test', 't': int(time.time()), 'title': 'Test: this is how Night Watch rings', 'text': 'Nothing happened.'}; RING.append(NIGHT['test'])
            for r in RING:
                if m.get('heard') == r['id']: r['heard'] = int(time.time())
                if m.get('done') == r['id']: r['done'] = int(time.time())
            return self.out(200, NIGHT)
        if self.path == '/api/widget': LOOK.update(json.loads(b)['look']); return self.out(200, {'ok': True, 'look': LOOK})
        if self.path == '/api/echo': return self.out(200, {'x': self.headers.get('X-BTC'), 'body': json.loads(b)})
        if self.path == '/api/unlock': return self.out(200, {'ok': 1}, Set_Cookie='btcpf=123.abc; Path=/api/; Max-Age=2592000; HttpOnly; SameSite=Strict')
        self.out(404, {'error': 'not found'})


ThreadingHTTPServer((sys.argv[1], int(sys.argv[2])), S).serve_forever()
