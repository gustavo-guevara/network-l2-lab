#!/usr/bin/env python3
"""payments-backend: a tiny HTTP service that runs inside the 'backend' network namespace.
It stands in for another team's server (10.50.0.2). Port comes from /opt/netlab/backend.conf."""
import json, time, random
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CONF = "/opt/netlab/backend.conf"

def load_conf():
    conf = {"PORT": "8080"}
    try:
        with open(CONF) as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    k, v = line.split("=", 1)
                    conf[k.strip()] = v.strip()
    except FileNotFoundError:
        pass
    return conf

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"   # one request per connection; the server closes it after replying

    def do_GET(self):
        t0 = time.monotonic()
        if self.path == "/health":
            body = {"status": "UP"}
        elif self.path.startswith("/pay"):
            time.sleep(random.uniform(0.002, 0.008))      # ~5 ms of "work"
            body = {"status": "APPROVED", "auth": random.randint(100000, 999999)}
        else:
            self.send_error(404)
            return
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
        ms = (time.monotonic() - t0) * 1000
        print(f"served {self.path} to {self.client_address[0]} in {ms:.1f} ms", flush=True)

    def log_message(self, *args):
        pass  # we print our own line instead

if __name__ == "__main__":
    port = int(load_conf()["PORT"])
    print(f"payments-backend listening on 0.0.0.0:{port}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()
