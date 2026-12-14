#!/usr/bin/env bash
# Builds the lab "network": a separate network namespace called "backend" that acts as another
# server (10.50.0.2), joined to this VM (10.50.0.1) by a virtual cable (veth pair). Idempotent.
set -e
if ! ip netns list | grep -qw backend; then
  ip netns add backend
fi
if ! ip link show veth-app >/dev/null 2>&1; then
  ip link add veth-app type veth peer name veth-be
  ip link set veth-be netns backend
fi
ip addr replace 10.50.0.1/24 dev veth-app
ip link set veth-app up
ip netns exec backend ip addr replace 10.50.0.2/24 dev veth-be
ip netns exec backend ip link set veth-be up
ip netns exec backend ip link set lo up
