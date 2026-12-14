#!/usr/bin/env bash
# Return the lab to the healthy baseline.
REPO="$(cd "$(dirname "$0")/.." && pwd)"
echo "Restoring /etc/hosts..."
sudo sed -i '/# netlab$/d' /etc/hosts
echo "10.50.0.2 payments.internal  # netlab" | sudo tee -a /etc/hosts >/dev/null
echo "Restoring backend port and firewall..."
sudo cp "$REPO/config/backend.conf" /opt/netlab/backend.conf
sudo ip netns exec backend iptables -F INPUT
echo "Removing network impairment..."
sudo tc qdisc del dev veth-app root 2>/dev/null || true
echo "Restoring client config..."
sudo cp "$REPO/config/client.conf" /opt/netlab/client.conf
sudo systemctl restart payments-backend
sleep 1
sudo systemctl restart checkout-client
sudo systemctl reset-failed checkout-client payments-backend 2>/dev/null
sleep 3
echo "Lab reset. Last calls:"
sudo journalctl -u checkout-client -n 3 --no-pager -o cat
