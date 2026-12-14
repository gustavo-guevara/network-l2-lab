# RUNBOOK — network-l2-lab

Method for any "can't connect" ticket: **go up the layers and stop at the first one that fails.**

```
1. DNS     does the name resolve, and to the RIGHT IP?      getent hosts <name>
2. IP      does the host answer?                           ping <ip>   (ICMP may be blocked: not conclusive alone)
3. TCP     is the port open from here?                     nc -zv -w 2 <ip> <port>
4. App     does the service answer, and how fast?          curl -w timings
```

`bash scripts/probe.sh` runs the four steps. `bash scripts/backend.sh` gives you a shell "on" the payments
server (10.50.0.2) to check the other side. Always check **both ends**: "it works on my side" from either team
proves nothing about the path between them.

---

## INC-01 — Stale DNS record

```bash
bash incidents/01_dns_stale.sh
bash scripts/status.sh
```

Symptom: every call fails with `No route to host [EHOSTUNREACH]` or `Connection timed out`, and the log shows the
IP it resolved to: **10.50.0.9**, not 10.50.0.2.

```bash
getent hosts payments.internal      # what the app sees (follows /etc/nsswitch.conf: files, then DNS)
dig payments.internal +short        # asks the configured DNS server
grep nameserver /etc/resolv.conf    # on Ubuntu: 127.0.0.53 = systemd-resolved, which ALSO reads /etc/hosts
grep payments /etc/hosts
ping -c 3 10.50.0.9                 # Destination Host Unreachable: nobody owns that IP
ping -c 3 10.50.0.2                 # the real server answers
bash scripts/backend.sh ip -br addr # on the payments server: its IP is 10.50.0.2
```

Key lessons:
- **`getent` resolves like the application does; `dig`/`nslookup` ask the configured DNS server.** On Ubuntu that
  server is the local systemd-resolved stub (127.0.0.53), which also serves `/etc/hosts` — so here both
  return 10.50.0.9. Against a corporate DNS server (`dig @<dns-server>`), `/etc/hosts` is not involved, and
  if `getent` and `dig` disagree, a local override or the resolver order is the cause. Always test with
  what the app actually uses.
- `No route to host` on the same subnet = the ARP request for that IP got no answer: the address is dead.
  The two errors alternate: the first attempt waits ARP and hits our 2 s timeout (`timed out`); once the
  kernel marks the neighbor as failed it answers `No route to host` faster (~1 s).
- A dead dependency also slows the caller: each failed call blocked checkout for 1–2 s (4 calls in 8 s
  instead of 16).

Measured in the lab: `ping 10.50.0.9` → `From 10.50.0.1 Destination Host Unreachable`, 100% loss;
`ping 10.50.0.2` → 0% loss, 0.09 ms; the backend itself reports `10.50.0.2/24`.

Fix (in real life: the DNS team corrects the record; here the record is the hosts line):

```bash
sudo sed -i 's/^10\.50\.0\.9 payments\.internal/10.50.0.2 payments.internal/' /etc/hosts
getent hosts payments.internal
bash scripts/status.sh 10
```

Note for real DNS: after fixing a record, clients keep the old answer until the **TTL** expires; some apps
(the JVM) cache DNS on their own (`networkaddress.cache.ttl`) and need a restart.

---

## INC-02 — Wrong port + firewall (two changes, one window)

```bash
bash incidents/02_port_firewall.sh
bash scripts/status.sh
bash scripts/probe.sh
```

Symptom: `Connection timed out after 2000 ms`. DNS is right and **ping works**, so the host is alive — but TCP to
8080 gets no answer at all.

**Timed out vs refused:**
- *Refused* = the host answered with a TCP RST: "I'm here, nothing listens on that port". Instant.
- *Timed out* = nobody answered: something dropped the packet silently (a firewall `DROP`, wrong IP, routing).

Check the other side:

```bash
bash scripts/backend.sh ss -tlnp                 # what is listening, on which port
bash scripts/backend.sh iptables -L INPUT -n -v --line-numbers   # the pkts counter grows on the DROP rule
bash scripts/backend.sh curl -s localhost:8081/health            # "our health check is green": it is, on 8081
```

Two findings: the v5 deploy moved the service to **8081**, and SEC-418 added `DROP tcp dpt:8080`.
Their health check passes because it runs **locally on the server** — it never crosses the network path or the firewall.

Measured in the lab: our sockets sat in `SYN-SENT` (SYN sent, no reply at all), the DROP rule counter showed
`pkts 93`, and `ss -tlnp` on the server showed `LISTEN 0.0.0.0:8081`.

Fix one layer at a time and watch the error change:

```bash
bash scripts/backend.sh iptables -D INPUT -p tcp --dport 8080 -j DROP
bash scripts/probe.sh            # now: Connection refused in 0.45 ms, curl exit 7 (was: timed out, curl exit 28)
sudo sed -i 's/^PORT=.*/PORT=8080/' /opt/netlab/backend.conf && sudo systemctl restart payments-backend
bash scripts/probe.sh            # succeeded
bash scripts/status.sh 10
```

Which port is "right"? The one in the interface contract (8080). Roll back the provider's change; don't
silently re-point the client, or the next team that calls payments breaks too.

---

## INC-03 — Slow and lossy network path

```bash
bash incidents/03_latency_loss.sh
bash scripts/status.sh
```

Symptom: calls succeed but `connect=` is ~250 ms or more (it used to be ~0–1 ms), and some fail with timeouts.

**Split the time:** `connect=` is the TCP handshake = pure network round trip. If connect is slow, the app
can't be the cause — it isn't involved yet.

```bash
bash scripts/watch.sh backend        # payments' own log: "served /pay in 3-8 ms" — the server is fast
ping -c 20 10.50.0.2                 # rtt ~250 ms (was <1 ms) and packet loss
mtr -rwc 20 10.50.0.2                # per-hop loss and latency report: what the network team asks for
curl -s -o /dev/null -w "connect=%{time_connect} ttfb=%{time_starttransfer} total=%{time_total}\n" http://payments.internal:8080/health
```

Why some calls take ~1.25 s: a lost SYN is retransmitted after **1 second** (TCP's initial retransmission
timeout). With 10% loss, some handshakes need a retry; two losses in a row exceed the 2 s client timeout.

Measured in the lab: server log 3–14 ms per request; client `connect=0.280 ttfb=0.567 total=0.568`;
`ping` 279 ms avg with 5% loss; `mtr` 10% loss, 267 ms avg on the single hop. One `connect=1428ms` = a lost
SYN retransmitted after 1 s. Use short windows (`status.sh 10`) right after a change: a 30 s window mixes
healthy calls from before and hides how bad it is.

`mtr` shows one hop here (direct link). On a real network, the first hop where loss/latency appears tells
the network team which device or link to look at.

Find the cause (here it's a simulated link; in real life it's a switch, a saturated link, a VPN tunnel...):

```bash
tc qdisc show dev veth-app           # netem delay 250ms 50ms loss 10%
```

L2's job is the evidence, then escalation: ping/mtr output, timestamps, and "server-side time 5 ms vs
client-side 500 ms". Fix (the network team):

```bash
sudo tc qdisc del dev veth-app root
bash scripts/status.sh 10
```

---

## INC-04 — Socket leak (CLOSE_WAIT)

```bash
bash incidents/04_close_wait.sh
bash scripts/status.sh
```

Symptom: `lookup failed: Too many open files [EMFILE]`. In Linux every socket is a file descriptor, and
checkout-client is limited to 256 (`LimitNOFILE=256`).

```bash
ss -tan dst 10.50.0.2 | awk 'NR>1{print $1}' | sort | uniq -c    # hundreds of CLOSE-WAIT
sudo ss -tanp state close-wait dst 10.50.0.2 | head -5             # which process owns them (needs sudo: it runs as netlab)
PID=$(systemctl show -p MainPID --value checkout-client)
sudo ls /proc/$PID/fd | wc -l                                     # ~256
grep "open files" /proc/$PID/limits
bash scripts/backend.sh ss -tan state fin-wait-2 | head            # the other side waiting for our close (only for 60 s)
sysctl net.ipv4.tcp_fin_timeout                                    # 60: the server side gives up and cleans up
```

**CLOSE_WAIT means: the other side closed the connection and our process never called `close()`.**
It is always a bug in the process that owns the socket — not the network, not the server. (TIME_WAIT is
normal and expires on its own; lots of CLOSE_WAIT is never normal.)

The asymmetry is the proof: the server's FIN_WAIT_2 sockets were already gone (tcp_fin_timeout = 60 s), while
our 253 CLOSE_WAIT sockets stayed — nobody closes them but our own code.

Note the error text: `lookup failed: Too many open files`. It is not DNS — resolving a name means opening
`/etc/hosts`, and that needs a free descriptor. Where it breaks is not always the cause.

Why restarting only buys time: a restart frees all descriptors, and the leak refills 256 in ~18 s
(the client managed ~13 calls/s). Measured: 3 s after restart → 41 CLOSE-WAIT, 44/256 files;
18 s after → 253 CLOSE-WAIT, 256/256.

```bash
sudo systemctl restart checkout-client; sleep 3; bash scripts/status.sh 3    # OK for a moment...
sleep 15; bash scripts/status.sh 5                                           # ...and EMFILE again
```

Raising `LimitNOFILE` also only delays it. Fix (developer, v2.3.1): close every socket — `with socket...` /
try-with-resources in Java. Here:

```bash
sudo sed -i 's/^CLOSE_CONNECTIONS=.*/CLOSE_CONNECTIONS=true/' /opt/netlab/client.conf
sudo systemctl restart checkout-client
sleep 25; bash scripts/status.sh 10       # measured: 144 OK, 0 ERROR, no sockets left, 3/256 open files
```

---

## Reset

```bash
bash incidents/reset.sh
```
