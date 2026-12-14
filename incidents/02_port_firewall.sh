#!/usr/bin/env bash
# INC-02: payments v5 deploy changed the listening port, and a "security hardening"
# change added a firewall rule on the backend server. Two changes in the same window.
echo "[INC-02] payments team: deploying v5 and applying hardening ticket SEC-418..."
sudo sed -i 's/^PORT=.*/PORT=8081/' /opt/netlab/backend.conf
sudo systemctl restart payments-backend
sudo ip netns exec backend iptables -A INPUT -p tcp --dport 8080 -j DROP
sleep 8
sudo journalctl -u checkout-client -n 6 --no-pager -o cat
cat <<'MSG'

TICKET P1: "Checkout down again after last night's payments v5 release.
            Payments team: 'our health check is green, it must be your side'."

Your job: find what's wrong, on which server, and prove it with commands.
Start with: bash scripts/status.sh
MSG
