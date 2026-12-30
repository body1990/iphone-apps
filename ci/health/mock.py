"""A pretend Pi for the test on the pretend iPhone: the same door, an invented person, and it writes down what arrives.
python3 mock.py <host> <port> <www> <out.json>"""
import base64, hashlib, hmac, json, pathlib, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit
host, port, www, out = sys.argv[1], int(sys.argv[2]), pathlib.Path(sys.argv[3]), pathlib.Path(sys.argv[4])
ALL = {'score': 87, 'rest': 60, 'sleep': 7.4, 'steps': 8000, 'version': 1}
TOKEN = 'test-token-0123456789-abcdefghij'; H = hashlib.sha256(TOKEN.encode()).hexdigest(); D = hashlib.sha256(H.encode()).hexdigest()
LOG, GOT = [], {'start': [], 'end': [], 'parts': [], 'takes': []}
DUE = []                    # the pretend medicine is due about two minutes after the app has asked for the first time
DAY = 86400


def jobs(light):
    now = int(time.time()); t0 = now - now % DAY; L = []
    for k in ('sleep', 'rhr', 'hrv', 'steps.day', 'exercise.day', 'vo2', 'weight', 'dist.day', 'bp', 'spo2', 'steps', 'hr', 'workout'):
        L.append({'k': k, 'from': t0 - 30 * DAY, 'to': now, 'past': False})
        if not light: L += [{'k': k, 'from': t0 - (60 + 30 * i) * DAY, 'to': t0 - (30 + 30 * i) * DAY - 1, 'past': True} for i in range(4)]
    return sorted(L, key=lambda j: j['past'])


class S(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def out(self, code, d, **h):
        b = d if isinstance(d, bytes) else json.dumps(d).encode(); LOG.append(f'{self.command} {self.path.split("?")[0]} {code}'); save()
        self.send_response(code); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b)))
        for k, v in h.items(): self.send_header(k.replace('_', '-'), v)
        self.end_headers(); self.wfile.write(b)
    def ok(self): return f'mh={TOKEN}' in self.headers.get('Cookie', '')
    def do_GET(self):
        u = urlsplit(self.path); q = {k: v[0] for k, v in parse_qs(u.query).items()}
        if u.path == '/api/app/hello': return self.out(200, {'app': 'my-health', 'a': hmac.new(H.encode(), q['n'].encode(), hashlib.sha256).hexdigest() if q.get('d') == D else None})
        if u.path == '/api/me': return self.out(200, {'setup': False, 'in': self.ok(), 'wait': 0})
        if not self.ok(): return self.out(401, {'error': 'Please sign in'})
        if u.path == '/api/all': return self.out(200, ALL, ETag='"1"') if self.headers.get('If-None-Match') != '"1"' else self.out(304, b'')
        if u.path == '/api/app/pages':
            f = {p.name: p.read_bytes() for p in sorted(www.iterdir())}; t = hashlib.sha256(b''.join(f.values())).hexdigest()[:20]
            return self.out(200, {'tag': t} if q.get('have') == t else {'tag': t, 'files': {n: base64.b64encode(b).decode() for n, b in f.items()}})
        if u.path == '/api/med/plan':
            if not GOT.get('asked'): GOT['asked'] = q.get('d')
            if time.time() > (DUE[1] if DUE else 0): DUE[:] = [time.localtime(time.time() + 150), time.time() + 150]          # a new one when the last has rung
            t = time.strftime('%H:%M', DUE[0]) if DUE else '08:00'; d = time.strftime('%Y-%m-%d')
            return self.out(200, {'slots': [{'time': t, 'days': [], 'dates': [], 'title': 'Your medicine', 'body': 'Testamol 5 mg (1 tablet)'}, {'time': '03:00', 'days': [1, 7], 'dates': [], 'title': 'Your medicine', 'body': 'Weekly'}], 'open': [f'{d} {t}'], 'done': [], 'nag': 30})
        if u.path == '/api/sync': return self.out(200, {'synced': time.time(), 'version': 1})
        self.out(404, {'error': 'Not found'})
    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        if self.headers.get('X-MH') != '1': return self.out(403, {'error': 'not allowed'})
        if self.path == '/api/login': return self.out(200, {'ok': 1}, Set_Cookie=f'mh={TOKEN}; Path=/; Max-Age=1000; HttpOnly; SameSite=Strict') if json.loads(raw).get('pin') == '4711' else self.out(401, {'error': 'That PIN is not right'})
        if not self.ok(): return self.out(401, {'error': 'Please sign in'})
        b = json.loads(raw)
        if self.path == '/api/app/start': GOT['start'].append(b); return self.out(200, {'run': 'r1', 'jobs': jobs(b.get('light'))})
        if self.path == '/api/app/data': GOT['parts'] += b['parts']; return self.out(200, {'ok': 1, 'n': 1, 'left': 0})
        if self.path == '/api/app/end': GOT['end'].append(b); return self.out(200, {'ok': 1, 'n': 1, 'left': 0, 'msg': ''})
        if self.path == '/api/med/take': GOT['takes'].append(b)
        self.out(200, {'ok': 1, 'version': 1})


def save(): out.write_text(json.dumps({'log': LOG, **GOT}))
ThreadingHTTPServer((host, port), S).serve_forever()
