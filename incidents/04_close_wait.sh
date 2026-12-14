#!/usr/bin/env bash
# INC-04: checkout-client v2.3 never closes its sockets (connection leak -> CLOSE_WAIT).
echo "[INC-04] Deploying checkout-client v2.3 (higher throughput)..."
sudo sed -i 's/^CLOSE_CONNECTIONS=.*/CLOSE_CONNECTIONS=false/; s/^RATE=.*/RATE=20/' /opt/netlab/client.conf
sudo systemctl restart checkout-client
sleep 20
sudo journalctl -u checkout-client -n 6 --no-pager -o cat
cat <<'MSG'

TICKET P1: "Since checkout v2.3 went live, it works for a few seconds after every
            restart and then fails. The network team says the network is fine."

Your job: find the resource that runs out, which side of the connection owns the
problem, and why restarting only buys time.
Start with: bash scripts/status.sh
MSG
