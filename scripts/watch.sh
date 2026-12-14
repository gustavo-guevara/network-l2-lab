#!/usr/bin/env bash
# Live log of checkout-client (Ctrl+C to stop). Use "backend" to follow the payments-backend log.
if [[ "${1:-}" == "backend" ]]; then
  exec sudo journalctl -fu payments-backend -o cat
fi
exec sudo journalctl -fu checkout-client -o cat
