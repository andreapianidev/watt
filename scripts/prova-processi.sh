#!/bin/bash
# Accende un carico noto (un core al 100%) e controlla che l'helper lo misuri.
#   ./scripts/prova-processi.sh [percorso/watt-helper]
set -euo pipefail
HELPER="${1:-$(dirname "$0")/../build.noindex/Watt.app/Contents/MacOS/watt-helper}"
yes >/dev/null & LOAD=$!
trap 'kill $LOAD 2>/dev/null' EXIT
sleep 1
top -l 2 -s 2 -pid $LOAD -stats pid,cpu | tail -1 > /tmp/watt-top.$$ &
MEASURED=$("$HELPER" --processes | awk -v p=$LOAD '$1==p {print $2}')
wait $! || true
EXPECTED=$(awk '{print $2}' /tmp/watt-top.$$); rm -f /tmp/watt-top.$$
echo "watt: ${MEASURED:-assente}%   top: ${EXPECTED}%"
awk -v a="${MEASURED:-0}" -v b="$EXPECTED" 'BEGIN { d=a-b; if (d<0) d=-d; exit !(a>0 && d<=20) }' \
    && echo "OK" || { echo "DIVERSI"; exit 1; }
