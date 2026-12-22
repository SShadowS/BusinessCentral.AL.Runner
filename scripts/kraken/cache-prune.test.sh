#!/bin/bash
# Test of cache-prune.sh on a made-up cache: only idle, tagged, unlisted build folders go, oldest first, until the cap holds.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d); trap '[ -n "${P:-}" ] && kill $P 2>/dev/null; rm -rf "$T"' EXIT
fail(){ echo "FAIL: $*"; exit 1; }
mk(){ mkdir -p "$T/$1/release"; head -c 3M /dev/urandom > "$T/$1/release/bin"; [ "$3" = tag ] && echo x > "$T/$1/CACHEDIR.TAG"; find "$T/$1" -exec touch -d "$2 days ago" {} +; }
mk oldest 30 tag; mk older 20 tag; mk kept 40 tag; mk untagged 50 no; mk extra 45 tag; echo n > "$T/extra/notes.md"; touch -d "45 days ago" "$T/extra/notes.md" "$T/extra"; mk busy 35 tag; mk fresh 0 tag
( cd "$T/busy/release" && exec sleep 60 ) & P=$!; sleep 0.3
printf '# why\nkept  # pinned\n' > "$T/KEEP"
run(){ CACHE_DIR="$T" CACHE_CAP_MB="$1" CACHE_IDLE_DAYS=3 "$HERE/cache-prune.sh" --now; }
out=$(run 100) || fail "rc under the cap"; [ -z "$out" ] || fail "spoke under the cap: $out"; [ -d "$T/oldest" ] || fail "deleted under the cap"
out=$(run 21); [ ! -d "$T/oldest" ] || fail "oldest idle folder stayed: $out"; [ -d "$T/older" ] || fail "went on below the cap: $out"
echo "$out" | grep -q 'deleted oldest' || fail "deletion not reported: $out"
out=$(run 1); [ ! -d "$T/older" ] || fail "older stayed: $out"
for d in kept untagged extra busy fresh; do [ -d "$T/$d" ] || fail "$d was deleted"; done
echo "$out" | grep -q 'over the cap' || fail "still over the cap, not reported: $out"
CACHE_DIR="$T" CACHE_CAP_MB=1 CACHE_IDLE_DAYS=3 "$HERE/cache-prune.sh" >/dev/null; mk later 9 tag
out=$(CACHE_DIR="$T" CACHE_CAP_MB=1 CACHE_IDLE_DAYS=3 "$HERE/cache-prune.sh"); [ -d "$T/later" ] && [ -z "$out" ] || fail "ran twice in a day: $out"
echo PASS
