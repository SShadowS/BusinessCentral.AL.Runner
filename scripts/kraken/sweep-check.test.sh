#!/bin/bash
# Test for sweep-check.sh with stubbed gh, git and kraken: first run saves, an unchanged second run prints nothing,
# a new maintainer comment and a merged (vanished) PR print as was:/now: lines. Run: bash scripts/kraken/sweep-check.test.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/state" "$T/handoff"
cat > "$T/bin/gh" <<'STUB'
#!/bin/bash
case "$*" in *"n=201"*) f=item ;; *"is:pr"*) f=pr ;; *) f=issue ;; esac
cat "$FIXTURES/$f.json"
STUB
printf '#!/bin/bash\necho "d6dc7741df2fabc\trefs/heads/main"\n' > "$T/bin/git"
printf '#!/bin/bash\necho "[]"\n' > "$T/bin/kraken"
chmod +x "$T/bin/"*
export PATH="$T/bin:$PATH" SWEEP_STATE_DIR="$T/state" SWEEP_HANDOFF="$T/handoff" FIXTURES="$T"
pr() { # $1 number, $2 maintainer comment time
  echo '{"data":{"search":{"issueCount":1,"nodes":[{"__typename":"PullRequest","number":'"$1"',"repository":{"name":"BusinessCentral.AL.Runner"},"state":"OPEN","mergeable":"MERGEABLE","headRefOid":"abcdef0123","commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"SUCCESS"}}}]},"comments":{"nodes":[{"author":{"login":"SShadowS"},"createdAt":"2026-12-20T10:00:00Z"},{"author":{"login":"maint"},"createdAt":"'"$2"'"}]}}]}}}'
}
echo '{"data":{"search":{"issueCount":0,"nodes":[]}}}' > "$T/issue.json"
fail() { echo "FAIL: $*"; exit 1; }
pr 101 2026-12-20T09:00:00Z > "$T/pr.json"
"$HERE/sweep-check.sh" | grep -q '^first run' || fail "first run"
[ -z "$("$HERE/sweep-check.sh")" ] || fail "unchanged run printed something"
pr 101 2026-12-20T11:00:00Z > "$T/pr.json"
out=$("$HERE/sweep-check.sh")
echo "$out" | grep -q '^now: PR Runner#101 OWED last-maint=2026-12-20T11:00' || fail "new comment not shown: $out"
echo '{"data":{"search":{"issueCount":0,"nodes":[]}}}' > "$T/pr.json"
out=$("$HERE/sweep-check.sh")
echo "$out" | grep -q '^was: PR Runner#101' || fail "vanished PR not shown: $out"
touch "$T/handoff/LETHAL-1.md"
"$HERE/sweep-check.sh" | grep -q '^now: relay LETHAL-1.md' || fail "relay not shown"
# UNKNOWN mergeability (GitHub recomputing after master moved) keeps the saved value: no change line.
pr 102 2026-12-20T09:00:00Z > "$T/pr.json"; "$HERE/sweep-check.sh" >/dev/null
sed 's/"MERGEABLE"/"UNKNOWN"/' "$T/pr.json" > "$T/pr2.json"; mv "$T/pr2.json" "$T/pr.json"
[ -z "$("$HERE/sweep-check.sh")" ] || fail "UNKNOWN mergeability reported as a change"

# A red run whose jobs are still going shows as FAILURE+running, so its end is a change of its own.
sed 's/{"state":"SUCCESS"}/{"state":"FAILURE"},"checkSuites":{"nodes":[{"status":"COMPLETED"},{"status":"IN_PROGRESS"}]}/; s/"UNKNOWN"/"MERGEABLE"/' "$T/pr.json" > "$T/pr2.json"; mv "$T/pr2.json" "$T/pr.json"
out=$("$HERE/sweep-check.sh")
echo "$out" | grep -q '^now: .*ci=FAILURE+running ' || fail "running red run not marked: $out"
sed 's/"IN_PROGRESS"/"COMPLETED"/' "$T/pr.json" > "$T/pr2.json"; mv "$T/pr2.json" "$T/pr.json"
out=$("$HERE/sweep-check.sh")
echo "$out" | grep -q '^now: .*ci=FAILURE ' || fail "end of a red run not shown: $out"

# Echoes of our own work (a reply that clears OWED, a push that starts a run) are saved but not printed; results still are.
pr 103 2026-12-20T11:00:00Z > "$T/pr.json"; "$HERE/sweep-check.sh" >/dev/null
sed 's/2026-12-20T10:00/2026-12-20T12:00/; s/abcdef0123/bbbbbbb123/; s/"SUCCESS"/"PENDING"/' "$T/pr.json" > "$T/pr2.json"; mv "$T/pr2.json" "$T/pr.json"
out=$("$HERE/sweep-check.sh"); [ -z "$out" ] || fail "echo of our own reply and push printed: $out"
grep -q 'Runner#103 - .*ci=PENDING head=bbbbbbb1' "$T/state/last.txt" || fail "echo not saved"
sed 's/"PENDING"/"SUCCESS"/' "$T/pr.json" > "$T/pr2.json"; mv "$T/pr2.json" "$T/pr.json"
out=$("$HERE/sweep-check.sh"); echo "$out" | grep -q '^now: .*#103 .*ci=SUCCESS' || fail "result after an echo not shown: $out"
sed 's/2026-12-20T11:00/2026-12-20T13:00/; s/"SUCCESS"/"PENDING"/' "$T/pr.json" > "$T/pr2.json"; mv "$T/pr2.json" "$T/pr.json"
out=$("$HERE/sweep-check.sh"); echo "$out" | grep -q '^now: .*#103 OWED' || fail "maintainer comment hidden by a push: $out"

# A maintainer comment and a later one of ours between two sweeps: nothing is owed by the clock, but it was never shown.
sed 's/2026-12-20T12:00/2026-12-20T15:00/; s/2026-12-20T13:00/2026-12-20T14:00/' "$T/pr.json" > "$T/pr2.json"; mv "$T/pr2.json" "$T/pr.json"
out=$("$HERE/sweep-check.sh"); echo "$out" | grep -q '^now: .*#103 - last-maint=2026-12-20T14:00' || fail "maintainer comment hidden by our own next comment: $out"

# An item of somebody else, listed in watch.txt: a reply and the merge show, an unchanged one is quiet.
echo "aldevtools/BusinessCentral.AL.Runner 201" > "$T/state/watch.txt"
item() { pr 201 "$1" | sed 's/{"data":{"search":{"issueCount":1,"nodes":\[\(.*\)\]}}}/{"data":{"repository":{"issueOrPullRequest":\1}}}/; s/"OPEN"/"'"$2"'"/' > "$T/item.json"; }
item 2026-12-20T09:00:00Z OPEN; "$HERE/sweep-check.sh" | grep -q '^now: PR Runner#201 - ' || fail "watched item not listed"
[ -z "$("$HERE/sweep-check.sh")" ] || fail "unchanged watched item printed"
item 2026-12-20T11:00:00Z OPEN; "$HERE/sweep-check.sh" | grep -q '^now: PR Runner#201 OWED' || fail "reply on a watched item not shown"
item 2026-12-20T09:30:00Z OPEN; "$HERE/sweep-check.sh" >/dev/null
item 2026-12-20T09:30:00Z MERGED; "$HERE/sweep-check.sh" | grep -q '^now: PR Runner#201 .*state=MERGED' || fail "merge of a watched item not shown"
echo '{"data":{"repository":{"issueOrPullRequest":null}}}' > "$T/item.json"
out=$("$HERE/sweep-check.sh"); [ "$out" = "ERROR gh item aldevtools/BusinessCentral.AL.Runner 201" ] || fail "unreadable watched item: $out"
rm "$T/state/watch.txt"

# A failed search keeps the saved state: no was: lines, only the error.
printf '#!/bin/bash\nexit 1\n' > "$T/bin/gh"
out=$("$HERE/sweep-check.sh")
echo "$out" | grep -q '^ERROR gh search' || fail "error not reported: $out"
echo "$out" | grep -q '^was:' && fail "failed search reported items as gone"
# Two overlapping runs do not share a temp file.
ls "$SWEEP_STATE_DIR" | grep -q '^new' && fail "temp file left behind"
echo PASS
