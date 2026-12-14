#!/usr/bin/env bash
# Our side of the story: what checkout-client is seeing right now (like an app dashboard).
WINDOW="${1:-30}"
echo "== checkout-client (last ${WINDOW}s)"
LOG="$(sudo journalctl -u checkout-client --since "-${WINDOW}s" -o cat --no-pager | grep -E ' (OK|ERROR) ')"
OK=$(grep -c ' OK ' <<<"$LOG"); ERR=$(grep -c ' ERROR ' <<<"$LOG")
printf "  service: %s   restarts: %s\n" "$(systemctl is-active checkout-client)" "$(systemctl show -p NRestarts --value checkout-client)"
printf "  calls: %d OK, %d ERROR\n" "$OK" "$ERR"
if (( OK > 0 )); then
  grep ' OK ' <<<"$LOG" | sed -E 's/.*connect=([0-9]+)ms total=([0-9]+)ms.*/\1 \2/' \
  | sort -k2 -n | awk '{c+=$1; t+=$2; v[NR]=$2} END {printf "  OK latency: avg connect=%.0f ms  avg total=%.0f ms  p95 total=%d ms\n", c/NR, t/NR, v[int((NR*95+99)/100)]}'
fi
if (( ERR > 0 )); then
  echo "  errors by type:"
  grep ' ERROR ' <<<"$LOG" | sed -E 's/^[0-9:]+ ERROR //; s/ after [0-9]+ ms$//' | sort | uniq -c | sort -rn | sed 's/^/   /'
fi
echo "== payments-backend (the other team's service)"
printf "  service: %s\n" "$(systemctl is-active payments-backend)"
echo "== checkout-client sockets to 10.50.0.2"
ss -tan dst 10.50.0.2 | awk 'NR>1{print $1}' | sort | uniq -c | sed 's/^/  /'
[[ -z "$(ss -tan dst 10.50.0.2 | tail -n +2)" ]] && echo "  (none)"
PID=$(systemctl show -p MainPID --value checkout-client)
if [[ "$PID" != "0" ]]; then
  printf "  open files: %s of %s (pid %s)\n" "$(sudo ls /proc/$PID/fd | wc -l)" \
    "$(awk '/Max open files/{print $4}' /proc/$PID/limits)" "$PID"
fi
