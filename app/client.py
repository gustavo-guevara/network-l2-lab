#!/usr/bin/env python3
"""checkout-client: calls the payments service over the network in a loop and logs every result.
Uses plain sockets so each network failure shows up with its real OS error.
Config: /opt/netlab/client.conf (TARGET, PORT, RATE, TIMEOUT, CLOSE_CONNECTIONS)."""
import errno, socket, time

CONF = "/opt/netlab/client.conf"

def load_conf():
    conf = {"TARGET": "payments.internal", "PORT": "8080", "RATE": "2",
            "TIMEOUT": "2", "CLOSE_CONNECTIONS": "true"}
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

def log(msg):
    print(time.strftime("%H:%M:%S") + " " + msg, flush=True)

def call(conf, leaked):
    host, port, timeout = conf["TARGET"], int(conf["PORT"]), float(conf["TIMEOUT"])
    t0 = time.monotonic()
    ms = lambda: (time.monotonic() - t0) * 1000
    ip = "?"
    try:
        ip = socket.getaddrinfo(host, port, socket.AF_INET, socket.SOCK_STREAM)[0][4][0]
    except socket.gaierror as e:
        log(f"ERROR {host}:{port} DNS lookup failed: {e.strerror} after {ms():.0f} ms")
        return
    except OSError as e:   # e.g. EMFILE: even reading /etc/hosts needs a file descriptor
        name = errno.errorcode.get(e.errno, str(e.errno))
        log(f"ERROR {host}:{port} lookup failed: {e.strerror} [{name}] after {ms():.0f} ms")
        return
    s = None
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.settimeout(timeout)
        s.connect((ip, port))
        t_conn = ms()
        s.sendall(f"GET /pay HTTP/1.0\r\nHost: {host}\r\n\r\n".encode())
        data = b""
        while True:
            chunk = s.recv(4096)
            if not chunk:
                break
            data += chunk
        status = data.split(b" ", 2)[1].decode() if data.startswith(b"HTTP/") else "???"
        log(f"OK {status} {host}:{port} ({ip}) connect={t_conn:.0f}ms total={ms():.0f}ms")
    except socket.timeout:
        log(f"ERROR {host}:{port} ({ip}) Connection timed out after {ms():.0f} ms")
    except ConnectionRefusedError:
        log(f"ERROR {host}:{port} ({ip}) Connection refused after {ms():.0f} ms")
    except OSError as e:
        name = errno.errorcode.get(e.errno, str(e.errno))
        log(f"ERROR {host}:{port} ({ip}) {e.strerror} [{name}] after {ms():.0f} ms")
    finally:
        if s is not None:
            if conf["CLOSE_CONNECTIONS"].lower() == "true":
                s.close()
            else:
                leaked.append(s)   # BUG (v2.3): the socket is never closed

if __name__ == "__main__":
    conf = load_conf()
    log(f"checkout-client started target={conf['TARGET']}:{conf['PORT']} rate={conf['RATE']}/s "
        f"timeout={conf['TIMEOUT']}s close_connections={conf['CLOSE_CONNECTIONS']}")
    leaked = []
    interval = 1.0 / float(conf["RATE"])
    while True:
        start = time.monotonic()
        call(conf, leaked)
        time.sleep(max(0.0, interval - (time.monotonic() - start)))
