#!/bin/bash
# cache-prune.sh: keeps the cargo build folders of ~/.cache/al-runtime under CACHE_CAP_MB (default 200 GB, as du counts).
# Over the cap it deletes the longest idle one first. It never deletes a folder without a CACHEDIR.TAG, one that KEEP lists, one
# used in the last CACHE_IDLE_DAYS days (default 3), one a process uses, or one that holds anything besides cargo output.
# Runs at most once a day (sweep-watch.sh calls it each round); --now skips that. Prints only what it deleted or could not solve.
set -uo pipefail
DIR=${CACHE_DIR:-$HOME/.cache/al-runtime}; CAP=${CACHE_CAP_MB:-204800}; IDLE=${CACHE_IDLE_DAYS:-3}; STAMP="$DIR/.cache-prune.stamp"
cd "$DIR" || exit 1
if [ "${1:-}" != --now ] && [ -n "$(find "$STAMP" -mmin -1440 2>/dev/null)" ]; then exit 0; fi
touch "$STAMP"
OWN='CACHEDIR.TAG|debug|release|tmp|\.rustc_info.json|\.rustdoc_fingerprint.json|flycheck[0-9]*|doc|dev|x86_64.*|package|nextest'
now=$(date +%s); total=0; list=
for tag in */CACHEDIR.TAG; do
  d=${tag%/CACHEDIR.TAG}; [ -f "$tag" ] && [ ! -L "$d" ] || continue
  mb=$(nice -n 19 du -sxm -- "$d" 2>/dev/null | cut -f1); total=$((total + mb))
  last=$(find "$d" -maxdepth 3 -printf '%T@\n' 2>/dev/null | sort -n | tail -1 | cut -d. -f1)
  list+="$last $mb $d"$'\n'
done
while read -r last mb d; do
  [ -n "$d" ] && [ "$total" -gt "$CAP" ] || continue
  [ $((now - last)) -gt $((IDLE * 86400)) ] || continue
  if sed 's/[[:space:]]*#.*//' KEEP 2>/dev/null | grep -qxF -- "$d"; then continue; fi
  [ -z "$(ls -A -- "$d" | grep -vxE "$OWN")" ] || continue
  users=$(ls -l /proc/[0-9]*/cwd /proc/[0-9]*/exe /proc/[0-9]*/fd/* 2>/dev/null)  # ls fails when a process ends meanwhile: read its output only
  [[ "$users"$'\n' != *"-> $(pwd -P)/$d"[/$'\n']* ]] || continue
  nice -n 19 rm -rf -- "$d" && total=$((total - mb)) && echo "cache-prune: deleted $d ($mb MB, idle $(((now - last) / 86400)) days)"
done < <(printf '%s' "$list" | sort -n)
[ "$total" -le "$CAP" ] || echo "cache-prune: build folders hold $total MB, over the cap of $CAP MB, and nothing more may be deleted: look at $DIR and KEEP"
exit 0
