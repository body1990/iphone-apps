"""A pretend Pi for the test on the pretend iPhone: the same door, an invented person, and it writes down what arrives.
python3 mock.py <host> <port> <www> <out.json>"""
import base64, hashlib, hmac, json, pathlib, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit
host, port, www, out = sys.argv[1], int(sys.argv[2]), pathlib.Path(sys.argv[3]), pathlib.Path(sys.argv[4])
ALL = {'score': 87, 'rest': 60, 'sleep': 7.4, 'steps': 8000, 'version': 1}
TOKEN = 'test-token-0123456789-abcdefghij'; H = hashlib.sha256(TOKEN.encode()).hexdigest(); D = hashlib.sha256(H.encode()).hexdigest()
LOG, GOT = [], {'start': [], 'end': [], 'parts': [], 'takes': [], 'signed': [], 'ticked': [], 'allowed': False}
DUE = []                    # the pretend medicine is due about two minutes after the app has asked for the first time
DAY = 86400


def jobs(light):
    now = int(time.time()); t0 = now - now % DAY; L = []
    for k in ('sleep', 'rhr', 'hrv', 'steps.day', 'exercise.day', 'vo2', 'weight', 'dist.day', 'bp', 'spo2', 'steps', 'hr', 'workout'):
        L.append({'k': k, 'from': t0 - 30 * DAY, 'to': now, 'past': False})
        if not light: L += [{'k': k, 'from': t0 - (60 + 30 * i) * DAY, 'to': t0 - (30 + 30 * i) * DAY - 1, 'past': True} for i in range(4)]
    return sorted(L, key=lambda j: j['past'])


def numbers():
    """What the widgets get: an invented person. A medicine is due right now."""
    n = time.localtime(); h = n.tm_hour + n.tm_min / 60; day = time.strftime('%Y-%m-%d', n); due = f'{n.tm_hour:02d}:00'; done = {(t['id'], t['time']) for t in GOT['ticked']}
    segs, t = [], -.8
    for k, m in ((1, 40), (0, 36), (1, 45), (2, 14), (3, 5), (1, 34), (0, 28), (1, 50), (2, 26), (1, 80), (2, 34), (1, 40), (2, 38)): segs.append([t, t + m / 60, k]); t += m / 60
    return {'day': day, 'score': 84, 'exact': 84.2, 'hist': [[739000 + 7 * i, 68 + .3 * i, 70 + .3 * i, 60 + .3 * i, 75, None if i < 5 else 66, 71] for i in range(53)], 'camp': {'gain': 3.6, 'title': 'More easy minutes'}, 'hr': [[m, 56 + m // 5 % 23] for m in range(0, int(h * 60), 5)],
            'steps': [300 + 90 * (i % 5) if 6 < i <= h else 0 for i in range(24)], 'total': 5210, 'goal': 8000, 'sport': [], 'night': {'day': day, 'hours': 7.1, 'segs': segs}, 'rhr': 56.0, 'hrv': 52.0, 'vo2': 43.9, 'vo2goal': 48.0, 'kg': 78.0, 'resp': 15.0,
            'age': {'age': 36.4, 'diff': -4.6}, 'ready': {'value': 74, 'key': 'moderate', 'sport': 'Strength, whole body'}, 'bed': {'up': 6.9, 'off': -.65},
            'meds': [{'id': i, 'time': t, 'name': x, 'state': 'taken' if (i, t) in done else ''} for i, t, x in ((1, due, 'Testamol'), (3, due, 'Testavit'), (2, '23:59', 'Vitamin'))], 'synced': int(time.time()), 'look': 'dark'}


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
        if u.path == '/test/allow': GOT['allowed'] = True; return self.out(200, {'ok': 1})
        if u.path == '/test/ticked': return self.out(200, {'n': len(GOT['ticked'])})
        if u.path == '/api/widget':
            if len(GOT['signed']) < 5: GOT['signed'].append([self.headers.get('X-MH-Widget'), 'GET', self.path, ''])
            return self.out(200, numbers() if GOT['allowed'] else {'code': '4821'})
        if u.path == '/api/me': return self.out(200, {'setup': False, 'in': self.ok(), 'wait': 0})
        if not self.ok(): return self.out(401, {'error': 'Please sign in'})
        if u.path == '/api/all': return self.out(200, ALL, ETag='"1"') if self.headers.get('If-None-Match') != '"1"' else self.out(304, b'')
        if u.path == '/api/app/pages':
            f = {p.name: p.read_bytes() for p in sorted(www.iterdir())}; t = hashlib.sha256(b''.join(f.values())).hexdigest()[:20]
            return self.out(200, {'tag': t} if q.get('have') == t else {'tag': t, 'files': {n: base64.b64encode(b).decode() for n, b in f.items()}})
        if u.path == '/api/med/plan':
            if not GOT.get('asked'): GOT['asked'] = q.get('d')
            if time.time() > (DUE[1] - 75 if DUE else 0): DUE[:] = [time.localtime(time.time() + 150), time.time() + 150]          # a new one when the last has rung or its minute may have begun
            t = time.strftime('%H:%M', DUE[0]) if DUE else '08:00'; d = time.strftime('%Y-%m-%d')
            return self.out(200, {'slots': [{'time': t, 'days': [], 'dates': [], 'title': 'Your medicine', 'body': 'Testamol 5 mg (1 tablet)'}, {'time': '03:00', 'days': [1, 7], 'dates': [], 'title': 'Your medicine', 'body': 'Weekly'}], 'open': [f'{d} {t}'], 'done': [], 'nag': 30})
        if u.path == '/api/sync': return self.out(200, {'synced': time.time(), 'version': 1})
        self.out(404, {'error': 'Not found'})
    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        if self.headers.get('X-MH') != '1': return self.out(403, {'error': 'not allowed'})
        if self.path == '/api/widget/take': GOT['ticked'].append(json.loads(raw)); GOT['signed'].append([self.headers.get('X-MH-Widget'), 'POST', self.path, raw.decode()]); return self.out(200, {'ok': 1, 'n': 1})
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
