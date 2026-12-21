#!/bin/bash
# Test for sweep-check.sh with stubbed gh, git and kraken: first run saves, an unchanged second run prints nothing,
# a new maintainer comment and a merged (vanished) PR print as was:/now: lines. Run: bash scripts/kraken/sweep-check.test.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/state" "$T/handoff"
cat > "$T/bin/gh" <<'STUB'
#!/bin/bash
case "$*" in *"is:pr"*) f=pr ;; *) f=issue ;; esac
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
echo PASS
