#!/usr/bin/env bash
# The L2 connectivity checklist, one layer at a time:  bash scripts/probe.sh [host] [port]
HOST="${1:-payments.internal}"; PORT="${2:-8080}"
echo "1) DNS      getent hosts $HOST"
IP="$(getent hosts "$HOST" | awk '{print $1; exit}')"
if [[ -z "$IP" ]]; then echo "   FAIL: name does not resolve"; exit 1; fi
echo "   $HOST -> $IP"
echo "2) PING     ping -c 5 -i 0.2 -W 1 $IP"
ping -c 5 -i 0.2 -W 1 "$IP" 2>&1 | grep -E 'packet loss|rtt|Unreachable' | sort -u | sed 's/^/   /'
echo "3) TCP      nc -zv -w 2 $IP $PORT"
nc -zv -w 2 "$IP" "$PORT" 2>&1 | sed 's/^/   /'
echo "4) HTTP     curl http://$HOST:$PORT/health"
curl -s -o /dev/null -m 5 -w "   code=%{http_code}  dns=%{time_namelookup}s  connect=%{time_connect}s  total=%{time_total}s\n" \
     "http://$HOST:$PORT/health" || echo "   FAIL (curl exit $?)"
