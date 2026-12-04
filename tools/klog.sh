#!/usr/bin/env bash
# Captures GoldHEN klog (TCP 3232) into a timestamped file. usage: klog.sh <ps4-ip> [outfile]
#   (or set PS4_IP in the environment and omit the first argument)
IP="${1:-${PS4_IP:?usage: klog.sh <ps4-ip> [outfile], or set PS4_IP}}"; OUT="${2:-$HOME/ps4/logs/klog-$(date +%Y%m%d-%H%M%S).txt}"
echo "klog -> $OUT"; nc "$IP" 3232 | tee -a "$OUT"
