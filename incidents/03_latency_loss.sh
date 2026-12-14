#!/usr/bin/env bash
# INC-03: a degraded network link between the app and the payments server
# (simulated with tc netem: +250 ms delay, 10% packet loss).
echo "[INC-03] Something happens on the network path..."
sudo tc qdisc replace dev veth-app root netem delay 250ms 50ms loss 10% || {
  echo "tc netem not available (see setup.sh output)"; exit 1; }
sleep 15
sudo journalctl -u checkout-client -n 8 --no-pager -o cat
cat <<'MSG'

TICKET P2: "Checkout is very slow and some payments fail with timeouts.
            Payments team: 'our logs show every request answered in under 10 ms'."

Your job: prove whether the time is spent in the app or in the network, and
gather the evidence the network team will need.
Start with: bash scripts/status.sh
MSG
