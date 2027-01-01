#!/bin/bash
# sweep-check.sh: the orchestrator's /loop sweep as a script (TOOL-06). Prints only what changed since the last run.
# State: $SWEEP_STATE_DIR (default ~/.cache/al-runtime/sweep-state). Read-only on GitHub: four GraphQL searches per run.
# The searches find only what our account opened. Items of others that we wait on go in $SWEEP_STATE_DIR/watch.txt, one
# "<repo> <number>" per line: one more query each, and their merge or close shows as state=.
#   --state   print the full current state instead of the difference
set -euo pipefail
DIR=${SWEEP_STATE_DIR:-$HOME/.cache/al-runtime/sweep-state}; mkdir -p "$DIR"
LAST=$DIR/last.txt
# A private file per run: the watcher and a manual --state run may overlap (2026-12-21 08:47Z mangled a shared new.txt).
NEW=$(mktemp "$DIR/new.XXXXXX"); trap 'rm -f "$NEW"' EXIT
AUTHOR=${SWEEP_AUTHOR:-SShadowS}
fields='... on PullRequest{__typename number repository{name} state mergeable headRefOid
    commits(last:1){nodes{commit{statusCheckRollup{state} checkSuites(first:30){nodes{status}}}}}
    comments(last:20){nodes{author{login} createdAt}}}
  ... on Issue{__typename number repository{name} state
    comments(last:20){nodes{author{login} createdAt}}}'
q='query($q:String!){search(query:$q,type:ISSUE,first:100){issueCount nodes{'$fields'}}}'
one='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issueOrPullRequest(number:$n){'$fields'}}}'
# Reads one search answer and prints a line per item; $1 names it in the warning.
rows() { python3 -c '
import sys,json
d=json.load(sys.stdin); me=sys.argv[1]
# GitHub answers UNKNOWN while it recomputes mergeability after master moves: keep the saved value then.
saved={}
try:
    for l in open(sys.argv[3]):
        f=l.split()
        if len(f)>4 and f[0]=="PR": saved[f[1]]=f[4]
except OSError: pass
if d["data"]["search"]["issueCount"]>100: print("WARN more than 100 open items, list truncated: "+sys.argv[2])
for n in d["data"]["search"]["nodes"]:
    if not n: continue
    cs=n["comments"]["nodes"]
    mine=max([c["createdAt"] for c in cs if (c["author"] or {}).get("login")==me] or [""])
    theirs=[c["createdAt"] for c in cs if (c["author"] or {}).get("login") not in (me,None)]
    last=max(theirs or [""])
    owed="OWED" if last>mine else "-"
    kind="PR" if n["__typename"]=="PullRequest" else "IS"
    extra=""
    if kind=="PR":
        commit=(n["commits"]["nodes"] or [{}])[0].get("commit") or {}
        roll=commit.get("statusCheckRollup") or {}
        m=n["mergeable"]
        if m=="UNKNOWN": m=saved.get("%s#%d"%(n["repository"]["name"].split(".")[-1],n["number"]),m)
        # The rollup says FAILURE from the first red job on: mark a run that still has jobs to go, so its end shows.
        # Do not ask the rollup for its contexts: its state then counts older, replaced runs of the commit too.
        ci=roll.get("state") or "none"
        suites=(commit.get("checkSuites") or {}).get("nodes") or []
        if ci=="FAILURE" and any(c["status"]!="COMPLETED" for c in suites): ci+="+running"
        extra=" %s ci=%s head=%s"%(m,ci,n["headRefOid"][:8])
    if n["state"]!="OPEN": extra+=" state="+n["state"]
    print("%s %s#%d %s last-maint=%s%s"%(kind,n["repository"]["name"].split(".")[-1],n["number"],owed,last[:16],extra))
' "$AUTHOR" "$1" "$LAST" 2>/dev/null; }
for repo in aldevtools/BusinessCentral.AL.Runner aldevtools/BusinessCentral.AL.Language.Tests; do
 for kind in pr issue; do
  gh api graphql -f q="repo:$repo author:$AUTHOR is:open is:$kind" -f query="$q" 2>/dev/null | rows "$repo $kind" >> "$NEW" || echo "ERROR gh search $repo $kind" >> "$NEW"
 done
done
if [ -f "$DIR/watch.txt" ]; then
 while read -r repo number; do
  [ -n "$number" ] || continue
  gh api graphql -f o="${repo%/*}" -f r="${repo#*/}" -F n="$number" -f query="$one" 2>/dev/null </dev/null \
   | jq -ce '{data:{search:{issueCount:1,nodes:[.data.repository.issueOrPullRequest // error("none")]}}}' 2>/dev/null \
   | rows "$repo $number" >> "$NEW" || echo "ERROR gh item $repo $number" >> "$NEW"
 done < "$DIR/watch.txt"
fi
echo "main $(git ls-remote https://github.com/aldevtools/BusinessCentral.AL.Runner.git refs/heads/main 2>/dev/null | cut -c1-12)" >> "$NEW"
echo "coord-open $(kraken coord questions 2>/dev/null | python3 -c 'import sys,json; print(" ".join(sorted(q.get("id","?") for q in json.load(sys.stdin))))' 2>/dev/null)" >> "$NEW"
# lethal relays land as LETHAL-* files at the top of the handoff folder; the newest one is enough to notice a new relay.
HANDOFF=${SWEEP_HANDOFF:-/coord/handoff}
echo "relay $(find "$HANDOFF" -maxdepth 1 -name 'LETHAL-*' -printf '%T@ %f\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)" >> "$NEW"
sort -o "$NEW" "$NEW"
if [ "${1:-}" = --state ]; then cat "$NEW"; exit 0; fi
# Prints the changed lines as was:/now:, without the echoes of our own work: a reply of ours (nothing owed any more) and
# a run that starts or is queued (new head or restart). They are saved all the same, so the run's result is a change.
changes() { python3 -c '
import sys
def load(p):
    d={}
    for l in open(p):
        f=l.split(); d[" ".join(f[:2]) if f[0] in ("PR","IS") else f[0]]=l.rstrip("\n")
    return d
def echo(a,b):
    a,b=a.split(),b.split()
    if b[0] not in ("PR","IS") or b[2]=="OWED": return False
    if a[3]!=b[3]: return False  # a maintainer comment that our own next comment covers was never shown
    if [x for x in a if x[:6]=="state="]!=[x for x in b if x[:6]=="state="]: return False  # merged or closed
    if b[0]=="IS": return True
    if b[4]=="CONFLICTING" and a[4]!=b[4]: return False
    return a[5]==b[5] and a[6]==b[6] or b[5] in ("ci=PENDING","ci=none")
old,new=load(sys.argv[1]),load(sys.argv[2])
for k in sorted(old.keys()|new.keys()):
    a,b=old.get(k),new.get(k)
    if a==b or (a and b and echo(a,b)): continue
    if a: print("was: "+a)
    if b: print("now: "+b)
' "$LAST" "$NEW"; }
# A failed search would show every item of that list as gone: keep the saved state and report the error only.
if grep -q '^ERROR' "$NEW"; then grep '^ERROR' "$NEW"; exit 0; fi
if [ -f "$LAST" ]; then changes; else echo "first run: $(wc -l < "$NEW") lines saved"; fi
mv "$NEW" "$LAST"; trap - EXIT
