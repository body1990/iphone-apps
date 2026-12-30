"""A pretend home for the test of My Home: remembers what it was told.   python3 mock.py <host> <port>"""
import json, sys, time, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
L = {'name': 'light', 'on': True, 'bright': 40, 'temp': 30, 'main': True, 'ring': {'on': True, 'hue': 120, 'sat': 100, 'bright': 80}}
TV = {'on': True, 'paired': True, 'volume': 11, 'muted': False, 'keys': (KEYS := [{'id': 'youtube.leanback.v4', 'name': 'YouTube'}, {'id': 'local.books', 'name': 'Books', 'sym': 'book.closed.fill'}, {'id': 'local.stories', 'name': 'Good night stories', 'short': 'Stories', 'sym': 'moon.zzz.fill'}, {'id': 'local.fish', 'name': 'Fish tank', 'short': 'Fish', 'sym': 'fish.fill'}]), 'apps': KEYS}
D = {'state': 'setup'}
DRY = {'state': 'ok', 'power': 'On', 'on': True, 'run': 'active', 'running': True, 'remain': '01:20:00', 'mins': 80, 'percent': 46, 'job': 'Drying', 'program': 'Course 51', 'dry': 'Normal', 'wrinkle': False, 'kidslock': False, 'energy_wh': 8000, 'remote': True, 'buzzer': 'High', 'tank': True, 'melody': '3', 'watts': 500, 'drumlight': False, 'water': 60}
P = [{'name': 'pi-one', 'on': True, 'up': 700000, 'load': .2, 'temp': 50, 'mem': 42, 'disk': 26, 'weak': False, 'control': True}, {'name': 'pi-two', 'on': True, 'up': 300000, 'load': .1, 'temp': 44, 'mem': 7, 'disk': 17, 'weak': True, 'control': True, 'hole': True}]
ECO = 'Dishcare.Dishwasher.Program.Eco50'; READY = {'state': 'ready', 'name': 'Test dishwasher', 'door': False, 'remote': True, 'programs': [{'key': ECO, 'name': 'Eco 50°'}, {'key': 'Dishcare.Dishwasher.Program.Quick45', 'name': 'Quick 45°'}]}

ARM = {}


class S(BaseHTTPRequestHandler):
    def log_message(self, *a): print(self.command, self.path, a[1] if len(a) > 1 else '', flush=True)
    def out(self, c, d): b = json.dumps(d).encode(); self.send_response(c); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        if D['state'] == 'waiting' and time.time() > D['t']: D.clear(); D.update(READY, state='off')
        self.out(200, {'at': time.time(), 'armed': [k for k, v in list(ARM.items()) if v > time.time()], 'lights': [L], 'tv': TV, 'dish': D, 'dryer': DRY, 'pis': P}) if self.path.startswith('/api/home') else self.out(200, {})
    def do_POST(self):
        b = json.loads(self.rfile.read(int(self.headers.get('Content-Length') or 0)) or b'{}'); u = urllib.parse.urlsplit(self.path); p = u.path.split('/')[2:]
        if self.headers.get('X-TV') != '1': return self.out(403, {'error': 'not allowed'})
        ARM.clear()
        if p[0] == 'arm': ARM[p[1]] = time.time() + 15; return self.out(200, {'msg': 'Tap again'})
        if p[0] == 'light':
            q = {k: int(v[0]) for k, v in urllib.parse.parse_qs(u.query).items()}; r = L['ring']
            if p[2] in ('on', 'off'): L['on'] = L['main'] = p[2] == 'on'; r['on'] = r['on'] and L['on']
            L['main'] = bool(q.get('main', L['main'] or 'bright' in q or 'temp' in q)); r['on'] = bool(q.get('ring', r['on'] or any(k in q for k in ('hue', 'sat', 'glow'))))
            for k in ('bright', 'temp'): L[k] = q.get(k, L[k])
            r.update(hue=q.get('hue', r['hue']), sat=q.get('sat', r['sat']), bright=q.get('glow', r['bright'])); L['on'] = L['main'] or r['on']
            return self.out(200, {'msg': 'ok', 'light': L})
        if p[0] in ('on', 'off'): TV['on'] = p[0] == 'on'; return self.out(200, {'msg': 'Switching ' + p[0]})
        if p[0] == 'tv': TV.update({'volume': {'volume': int(p[2])}, 'mute': {'muted': p[2] == '1'}}[p[1]] if p[1] != 'open' else {'opened': p[2], 'on': True}); return self.out(200, {'msg': 'ok'})
        if p[0] == 'pi':
            if p[2].startswith('hole'): P[1]['hole'] = p[2] == 'hole-on'
            return self.out(200, {'msg': f'{p[1]} restarts. It is back in about a minute.' if p[2] == 'restart' else 'ok'})
        if p == ['dish', 'connect']:
            if len(b.get('id', '')) < 16: return self.out(502, {'error': 'This does not look like a Client ID and a Client Secret. Please copy both again.'})
            D.clear(); D.update(state='waiting', link='http://100.66.0.1:8202/allow', code='ABCD-1234', t=time.time() + 6); return self.out(200, {'link': D['link'], 'code': D['code']})
        if p[0] == 'dish':
            D['state'] = {'on': 'ready', 'off': 'off', 'start': 'run', 'stop': 'ready', 'pause': 'pause', 'resume': 'run'}[p[1]]
            if p[1] == 'start': D.update(program='Eco 50°', end=time.time() + 7500, progress=12)
            return self.out(200, {'msg': 'Started' if p[1] == 'start' else 'ok'})
        if p[0] == 'dryer':
            if len(p) == 3:
                if p[1] == 'dry': DRY['dry'] = p[2]
                elif p[1] == 'wrinkle': DRY['wrinkle'] = p[2] == 'On'
                elif p[1] == 'buzzer': DRY['buzzer'] = p[2]
                elif p[1] == 'melody': DRY['melody'] = p[2]
                elif p[1] == 'light': DRY['drumlight'] = p[2] == 'On'
            elif p[1] in ('start', 'resume'): DRY.update(run='active', running=True)
            elif p[1] == 'pause': DRY.update(run='pause', running=False)
            elif p[1] == 'stop' and DRY['run'] == 'idle': pass
            elif p[1] == 'stop': DRY.update(run='idle', running=False, on=True)
            return self.out(200, {'msg': 'Done'})
        self.out(404, {'error': 'not found'})


ThreadingHTTPServer((sys.argv[1], int(sys.argv[2])), S).serve_forever()
