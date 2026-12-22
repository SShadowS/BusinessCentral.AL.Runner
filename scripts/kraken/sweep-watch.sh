#!/bin/bash
# sweep-watch.sh: runs sweep-check.sh every SWEEP_EVERY seconds (default 600) and wakes the orchestrator with one
# `hc send` only when something changed (TOOL-06). Writes a heartbeat file that the orchestrator's fallback /loop checks.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
DIR=${SWEEP_STATE_DIR:-$HOME/.cache/al-runtime/sweep-state}; mkdir -p "$DIR"
TARGET=${SWEEP_TARGET:-orchestrator}; EVERY=${SWEEP_EVERY:-600}
while true; do
  out=$("$HERE/sweep-check.sh" 2>&1); rc=$?
  date -u +%FT%H:%M:%SZ > "$DIR/heartbeat"
  if [ $rc -ne 0 ]; then out="sweep-check failed rc=$rc: $(echo "$out" | tail -3)"; fi
  pruned=$("$HERE/cache-prune.sh" 2>&1); [ -z "$pruned" ] || out="${out:+$out$'\n'}$pruned"
  if [ -n "$out" ]; then
    n=$(echo "$out" | wc -l)
    msg="sweep-watch $(date -u +%H:%MZ), $n change line(s): $(echo "$out" | head -25 | tr '\n' ';' | cut -c1-1800)"
    hc send "$TARGET" "$msg" >/dev/null 2>&1 || echo "$(date -u +%FT%H:%MZ) hc send failed" >> "$DIR/watch.log"
    echo "$(date -u +%FT%H:%MZ) sent $n" >> "$DIR/watch.log"
  fi
  sleep "$EVERY"
done
