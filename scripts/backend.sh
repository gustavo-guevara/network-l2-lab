#!/usr/bin/env bash
# "SSH into the backend server": run commands inside the backend network namespace (10.50.0.2).
#   bash scripts/backend.sh                  -> interactive shell (exit with: exit)
#   bash scripts/backend.sh ss -tlnp         -> one command
if (( $# == 0 )); then
  exec sudo ip netns exec backend env PS1='[backend 10.50.0.2]# ' bash --norc
fi
exec sudo ip netns exec backend "$@"
