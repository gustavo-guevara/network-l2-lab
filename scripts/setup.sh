#!/usr/bin/env bash
# One-time setup for network-l2-lab. Run inside the VM from the repo folder:  bash scripts/setup.sh
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
step() { echo; echo "==> $*"; }

step "Installing network tools (only the missing ones)"
NEED=()
command -v ip       >/dev/null || NEED+=(iproute2)
command -v iptables >/dev/null || NEED+=(iptables)
command -v dig      >/dev/null || NEED+=(bind9-dnsutils)
command -v nc       >/dev/null || NEED+=(netcat-openbsd)
command -v mtr      >/dev/null || NEED+=(mtr-tiny)
command -v tcpdump  >/dev/null || NEED+=(tcpdump)
command -v ping     >/dev/null || NEED+=(iputils-ping)
command -v curl     >/dev/null || NEED+=(curl)
if (( ${#NEED[@]} )); then
  sudo apt-get update -qq && sudo apt-get install -y -qq "${NEED[@]}"
else
  echo "All tools present."
fi

step "Checking traffic control (tc netem) for INC-03"
if sudo modprobe sch_netem 2>/dev/null; then
  echo "sch_netem available."
else
  echo "sch_netem missing; installing linux-modules-extra-$(uname -r)..."
  sudo apt-get install -y -qq "linux-modules-extra-$(uname -r)" && sudo modprobe sch_netem \
    && echo "sch_netem available." || echo "WARNING: netem not available; INC-03 will not work."
fi

step "Installing the lab to /opt/netlab"
id netlab >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin netlab
sudo mkdir -p /opt/netlab
sudo cp "$REPO"/app/backend.py "$REPO"/app/client.py "$REPO"/app/netns-up.sh /opt/netlab/
sudo cp "$REPO"/config/backend.conf "$REPO"/config/client.conf /opt/netlab/
sudo chmod 755 /opt/netlab/netns-up.sh
sudo chmod 644 /opt/netlab/*.py /opt/netlab/*.conf

step "Name resolution: payments.internal -> 10.50.0.2 in /etc/hosts"
sudo sed -i '/# netlab$/d' /etc/hosts
echo "10.50.0.2 payments.internal  # netlab" | sudo tee -a /etc/hosts >/dev/null
getent hosts payments.internal

step "systemd units"
sudo cp "$REPO"/systemd/*.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now netlab-netns.service >/dev/null 2>&1
sudo systemctl enable --now payments-backend.service >/dev/null 2>&1
sleep 1
sudo systemctl enable checkout-client.service >/dev/null 2>&1
sudo systemctl restart checkout-client.service

step "Network"
ip -br addr show veth-app
sudo ip netns exec backend ip -br addr show veth-be

step "Waiting for the first successful calls"
sleep 4
sudo journalctl -u checkout-client -n 5 --no-pager -o cat
echo
echo "Setup complete. Next: bash scripts/status.sh   and   bash scripts/probe.sh"
