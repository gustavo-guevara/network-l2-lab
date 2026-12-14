# network-l2-lab

**Level: Moderate** · L2 Production Support lab · Linux networking on Ubuntu 24.04

"The app can't connect" is one of the most common L2 tickets. This lab builds a two-server setup inside
one VM: our app **checkout-client** (10.50.0.1) calls **payments-backend** (10.50.0.2), which lives in its own
Linux network namespace joined by a virtual cable, so it behaves like a separate host with its own IP,
firewall and network link. Four incidents break the connection at four different layers:

| # | Incident | Symptom in our log | Layer | Tools |
|---|----------|--------------------|-------|-------|
| 01 | DNS migration left a stale record | `No route to host` / `timed out` to an unexpected IP | Name resolution | `getent`, `dig`, `/etc/hosts` |
| 02 | Deploy changed the port + firewall hardening | `timed out`, then `Connection refused` | Transport (TCP) / firewall | `nc`, `ss -tlnp`, `iptables` |
| 03 | Degraded link: delay + packet loss | slow `connect=` times, sporadic timeouts | Network path | `ping`, `mtr`, `curl -w`, `tc` |
| 04 | App never closes sockets | `Too many open files [EMFILE]` | Our process | `ss` states, `/proc/<pid>/fd`, limits |

What the error tells you:

| Error | Meaning | Look at |
|-------|---------|---------|
| `Name or service not known` | the name doesn't resolve | DNS, `/etc/hosts` |
| `No route to host` | nobody answers at that IP (ARP fails on the local subnet) | the IP itself: is it the right one? |
| `Connection timed out` | packets are silently dropped | firewall, routing, wrong IP |
| `Connection refused` | the host is there, but nothing listens on that port | the service / its port |
| slow but OK | the path is degraded | latency/loss with `ping`/`mtr`, split `connect` vs `total` |
| `Too many open files` | the process ran out of file descriptors | leaked sockets (`CLOSE_WAIT`), limits |

## Layout

```
app/        backend.py (payments), client.py (checkout), netns-up.sh (builds the 2nd "server")
config/     backend.conf (port), client.conf (target, rate, timeout, close_connections)
systemd/    netlab-netns, payments-backend, checkout-client (LimitNOFILE=256)
scripts/    setup, status, probe (layer-by-layer checklist), backend (shell on 10.50.0.2), watch
incidents/  01..04 + reset
RUNBOOK.md  step-by-step diagnosis and fixes
```

## Run it

```bash
bash scripts/setup.sh
bash scripts/status.sh && bash scripts/probe.sh     # healthy baseline
bash incidents/01_dns_stale.sh
# ...follow RUNBOOK.md, then:
bash incidents/reset.sh
```

Python 3 standard library only; no external packages. All data is synthetic.
