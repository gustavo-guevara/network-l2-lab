#!/usr/bin/env bash
# INC-01: the DNS migration (CHG-2231) left payments.internal pointing to the old server IP.
echo "[INC-01] Applying CHG-2231 (DNS migration of payments.internal)..."
sudo sed -i 's/^10\.50\.0\.2 payments\.internal/10.50.0.9 payments.internal/' /etc/hosts
sleep 8
sudo journalctl -u checkout-client -n 6 --no-pager -o cat
cat <<'MSG'

TICKET P1: "Checkout is failing for every customer since 13:00.
            The payments team says their service is UP and healthy."

Your job: find at which layer the connection breaks, prove it, and fix it.
Start with: bash scripts/status.sh
MSG
