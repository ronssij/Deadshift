import http.server, os, sys
ROOT = sys.argv[1]; OUT = sys.argv[2]
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(s, *a, **k): super().__init__(*a, directory=ROOT, **k)
    def do_POST(s):
        rel = s.path.removeprefix('/save/')
        assert '..' not in rel
        dst = os.path.join(OUT, rel); os.makedirs(os.path.dirname(dst), exist_ok=True)
        n = int(s.headers['Content-Length']); open(dst, 'wb').write(s.rfile.read(n))
        s.send_response(200); s.end_headers(); s.wfile.write(b'ok')
    def log_message(s, *a): pass
http.server.ThreadingHTTPServer(('127.0.0.1', 8765), H).serve_forever()
