#!/usr/bin/env bash
# Captures GoldHEN klog (TCP 3232) into a timestamped file. usage: klog.sh [ip] [outfile]
IP="${1:-YOUR_PS4_IP}"; OUT="${2:-$HOME/ps4/logs/klog-$(date +%Y%m%d-%H%M%S).txt}"
echo "klog -> $OUT"; nc "$IP" 3232 | tee -a "$OUT"
