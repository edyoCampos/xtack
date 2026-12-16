#!/usr/bin/env bash
# Self-test for state.py and hooks/xtack-state.py. Run: skills/xtack/scripts/selftest-state.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); ST="python3 $here/state.py"; H="python3 -I $here/../../../hooks/xtack-state.py"
W=$(mktemp -d "${TMPDIR:-/tmp}/xtack-state-selftest-XXXXXX"); trap 'rm -rf "$W"' EXIT
fail=0; ok() { echo "ok: $1"; }; no() { echo "FAIL: $1"; fail=1; }
git init -q -b main "$W/r"; cd "$W/r"; git config user.email t@t; git config user.name t; git commit -q --allow-empty -m init
ev() { printf '{"hook_event_name":"%s","cwd":"%s"%s}' "$1" "$PWD" "${2:-}"; }
Q='Rodamos interrogate e blast-radius antes de implementar? Os dois, só um, ou pular?'

# (ii) offer -> automatic save before asking -> /clear -> resume
mkdir -p .xtack/artifacts/t1; echo plan >.xtack/artifacts/t1/plan.md
printf '{"task_id":"t1","playbook":"feature","stage":"plan-stop","plan":".xtack/artifacts/t1/plan.md","pending_decision":{"type":"offer-manual-skills","offered":["interrogate","blast-radius"],"question":"%s","awaiting":"operator"}}' "$Q" | $ST save >/dev/null
ev SessionEnd ',"reason":"clear"' | $H
out=$(ev SessionStart ',"source":"clear"' | $H | python3 -c 'import json,sys;print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])')
echo "$out" | grep -qF "$Q" && ok "resume text re-presents the exact question" || no "question lost"
echo "$out" | grep -q 'Do not replan and do not start the implementation' && ok "resume text forbids replanning and implementing" || no "resume rule"
echo "$out" | grep -q 'plan.md (on disk)' && ok "plan path shown" || no "plan path"
echo "$out" | grep -q WARNING && no "false warning on a fresh checkpoint" || ok "no warning when the checkpoint is fresh"
git status --short | grep -q xtack && no ".xtack leaks into git status" || ok ".xtack stays out of git"

# (iii) /clear with a stale checkpoint or none: warned in the next session
echo one >f; ev SessionEnd ',"reason":"clear"' | $H; ev SessionStart ',"source":"clear"' | $H | grep -q 'WARNING.*stale' && ok "stale checkpoint at /clear -> warning next session" || no "stale warning"
ev SessionStart ',"source":"clear"' | $H | grep -q WARNING && no "warning shown twice" || ok "warning is shown once"
echo two >>f; $ST check >/dev/null; [ $? -eq 1 ] && ok "second edit of an already dirty file is stale" || no "content change missed"
ev PreCompact ',"trigger":"manual"' | $H >/dev/null 2>&1; [ $? -eq 2 ] && ok "manual /compact blocked while stale" || no "compact not blocked"
ev PreCompact ',"trigger":"auto"' | $H >/dev/null 2>&1; [ $? -eq 0 ] && ok "auto compaction never blocked" || no "auto blocked"
X=$(mktemp -d "$W/n-XXXX"); git init -q "$X"; printf '<command-name>/xtack</command-name>' >"$X/t.jsonl"
(cd "$X" && printf '{"hook_event_name":"SessionEnd","reason":"clear","cwd":"%s","transcript_path":"%s/t.jsonl"}' "$X" "$X" | $H; git status --short | grep -q xtack && echo FAIL: "warn leaks into git" || echo ok: "no-checkpoint warning written and excluded from git"; printf '{"hook_event_name":"SessionStart","source":"clear","cwd":"%s"}' "$X" | $H | grep -q 'no checkpoint exists' && echo ok: "/xtack with no checkpoint -> warning" || echo FAIL: "no-checkpoint warning")

# validation, corrupt state, paused task, concurrency
echo '{"task_id":"t","playbook":"f"}' | $ST save >/dev/null 2>&1; [ $? -ne 0 ] && ok "save without stage refused" || no "stage-less save accepted"
echo '{"stage":"plan-stop"}' | $ST save >/dev/null 2>&1; [ $? -ne 0 ] && ok "save without task_id refused" || no "task_id-less save accepted"
echo '{"task_id":"t1","pending_decision":{"type":"x","offered":null,"question":"q","awaiting":"operator"}}' | $ST save >/dev/null 2>&1; [ $? -ne 0 ] && ok "non-list offered refused" || no "bad offered accepted"
echo '{"task_id":"t1","skills_run":["interrogate"]}' | $ST save >/dev/null 2>&1; [ $? -ne 0 ] && ok "string skills_run refused" || no "bad skills_run accepted"
echo '{"task_id":"t1","playbook":"feature","stage":"plan-stop","pending_decision":null,"decisions":["roda os dois"],"skills_run":[{"skill":"interrogate","summary":"2 findings","findings":".xtack/artifacts/t1/interrogate.md"}]}' | $ST save >/dev/null
$ST show | grep -q 'Already run, do not rerun: interrogate' && ok "findings recorded: interrogate is not rerun" || no "skills_run"
$ST pause; echo '{"task_id":"t1","stage":"implementing"}' | $ST save >/dev/null
$ST show | grep -c '^Paused task t1' | grep -q '^0$' && $ST show | grep -q 'Decided: roda os dois' && ok "saving a paused id resumes it with its history" || no "duplicate or lost paused task"
for i in $(seq 20); do echo "{\"task_id\":\"t1\",\"decisions\":[\"d$i\"]}" | $ST save >/dev/null & done; wait
[ "$(python3 -c 'import json;print(len(json.load(open(".xtack/state.json"))["active"]["decisions"]))')" = 21 ] && ok "20 parallel saves, none lost" || no "lost updates"
echo '{"task_id":"B","playbook":"bug-fix","stage":"planning"}' | $ST save >/dev/null; $ST show | grep -q 'Paused task t1' && ok "second task pauses the first" || no "no pause"
echo '{trunc' >.xtack/state.json; ev PreCompact ',"trigger":"manual"' | $H 2>&1 | grep -q 'corrupt' && ok "corrupt state.json named in the block message" || no "corrupt message"
$ST show | grep -q corrupt && ok "show reports a corrupt file" || no "show corrupt"
echo '{"task_id":"C","playbook":"feature","stage":"framing"}' | $ST save >/dev/null 2>&1; ls .xtack | grep -q corrupt && ok "save moves a corrupt file aside and recovers" || no "no recovery"
echo '{"task_id":"D","playbook":"feature","stage":"done"}' | $ST save >/dev/null; echo '{"task_id":"E","playbook":"feature","stage":"framing"}' | $ST save >/dev/null
$ST show | grep -q 'Paused task D' && no "finished task offered for resume" || ok "finished task is not offered for resume"

# active task at stage sent, no pending decision: show must still surface it
Y=$(mktemp -d "$W/s-XXXX"); git init -q "$Y"
o=$(cd "$Y" && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m i && echo '{"task_id":"sent1","playbook":"feature","stage":"sent","pending_decision":null,"next_steps":["PR open; wait for reviewer"]}' | $ST save >/dev/null && $ST show)
echo "$o" | grep -q 'task sent1' && echo "$o" | grep -q 'stage sent' && echo "$o" | grep -q 'Next steps: PR open; wait for reviewer' && ok "show surfaces an active task at stage sent with no pending decision" || no "show hides an active task without a pending decision"

# long decisions list: the injected text stays under the 2000-char preview and keeps the pending question first
L=$(mktemp -d "$W/l-XXXX"); git init -q "$L"
(cd "$L" && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m i && python3 - <<'PY' | $ST save >/dev/null
import json
print(json.dumps({"task_id":"long1","playbook":"feature","stage":"plan-stop","decisions":["decision %d %s" % (i, "x"*300) for i in range(60)],"pending_decision":{"type":"offer-manual-skills","offered":["interrogate"],"question":"PERGUNTA-EXATA-LONGA?","awaiting":"operator"}}))
PY
)
o=$(printf '{"hook_event_name":"SessionStart","source":"clear","cwd":"%s"}' "$L" | $H | python3 -c 'import json,sys;print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])')
[ "${#o}" -le 2000 ] && ok "SessionStart text with 60 long decisions is at most 2000 chars" || no "SessionStart text is ${#o} chars"
echo "$o" | grep -qF 'PERGUNTA-EXATA-LONGA?' && ok "pending question survives a long decisions list" || no "pending question lost"
# same commit, same tree, another branch: the checkpoint is stale and show names the current branch
B=$(mktemp -d "$W/b-XXXX"); git init -q -b main "$B"
(cd "$B" && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m i && echo '{"task_id":"br","playbook":"feature","stage":"plan-stop"}' | $ST save >/dev/null && git switch -q -c other)
o=$($ST show --root "$B")
echo "$o" | grep -q 'Disk: branch other,' && ok "show names the current branch" || no "show prints the saved branch"
echo "$o" | grep -q 'STALE:.*saved on main' && ok "a branch switch is stale" || no "branch switch not stale"

# skills_run without the findings key is refused: show would print "no file" and a resume would lose it
for bad in '{"skill":"interrogate","summary":"s","path":"a.md"}' '{"skill":"interrogate","findings":"a.md"}'; do
  echo "{\"task_id\":\"br\",\"skills_run\":[$bad]}" | $ST save --root "$B" >/dev/null 2>&1 && no "accepted $bad" || ok "refused $bad"
done

# gatilho 4: implementing never goes straight to done, even with nothing to send
G=$(mktemp -d "$W/g-XXXX"); git init -q -b main "$G"
save() { echo "$1" | $ST save --root "$G" >/dev/null 2>&1; }
save '{"task_id":"g4","playbook":"feature","stage":"implementing"}'
save '{"task_id":"g4","stage":"done"}' && no "implementing -> done accepted" || ok "implementing -> done refused"
save '{"task_id":"g4","stage":"send-stop"}'; save '{"task_id":"g4","stage":"done"}' && ok "send-stop -> done accepted" || no "send-stop -> done refused"
save '{"task_id":"g5","playbook":"feature","stage":"implementing"}'; save '{"task_id":"other","playbook":"feature","stage":"framing"}'
save '{"task_id":"g5","stage":"done"}' && no "paused implementing -> done accepted" || ok "paused implementing -> done refused"

# the hooks record what happened after the checkpoint, with no save from the model
A=$(mktemp -d "$W/a-XXXX"); git init -q -b main "$A.origin" --bare; git init -q -b main "$A"; cd "$A"
git config user.email t@t; git config user.name t; git commit -q --allow-empty -m init; git remote add origin "$A.origin"; git push -q -u origin main
tool() { printf '{"hook_event_name":"%s","cwd":"%s","tool_name":"Bash","tool_input":{"command":"%s"}}' "${2:-PostToolUse}" "$A" "$1" | $H; }
prompt() { printf '{"hook_event_name":"UserPromptSubmit","cwd":"%s","prompt":"%s"}' "$A" "$1" | $H; }
seen() { python3 -c 'import json;print("\n".join(o["what"] for o in json.load(open(".xtack/state.json"))["active"].get("observed",[])))'; }
echo '{"task_id":"a","playbook":"feature","stage":"sent"}' | $ST save >/dev/null
before=$(grep -E '"(updated_at|hash)"' .xtack/state.json)
tool 'ls'; [ -z "$(seen)" ] && ok "nothing observed when nothing changed" || no "false observation"
git commit -q --allow-empty -m "second change"; tool 'git commit'
seen | grep -q 'commit .*second change' && ok "commit recorded without a save" || no "commit not recorded"
tool 'ls'; [ "$(seen | grep -c 'second change')" = 1 ] && ok "commit recorded once" || no "commit recorded twice"
git push -q; tool 'git push && false' PostToolUseFailure
seen | grep -q '^pushed origin/main' && ok "push recorded, also when the command then fails" || no "push not recorded"
tool 'gh api -X PATCH repos/o/r/pulls/5 -F body=@b.md'; seen | grep -q '^PR write command' && ok "PR body update recorded" || no "PR update not recorded"
tool 'gh pr view 5'; [ "$(seen | grep -c '^PR write')" = 1 ] && ok "PR read not recorded" || no "PR read recorded"
git switch -q -c feat; tool 'git switch -c feat'; seen | grep -q '^branch changed to feat' && ok "branch switch recorded" || no "branch switch not recorded"
[ "$(grep -E '"(updated_at|hash)"' .xtack/state.json)" = "$before" ] && ok "observing does not refresh the checkpoint" || no "observing refreshed the checkpoint"
$ST check >/dev/null; [ $? -eq 1 ] && ok "checkpoint still stale after observing" || no "stale lost"
$ST show | grep -q 'Observed after the checkpoint.*second change' && ok "show prints what was observed" || no "show hides observations"
echo '{"task_id":"a","pending_decision":{"type":"t","offered":[],"question":"Q?","awaiting":"operator"}}' | $ST save >/dev/null
[ -z "$(seen)" ] && ok "a save clears the observed facts" || no "observations survive a save"
out=$(prompt '/compact'; prompt 'pode sim'); [ -z "$out" ] && ok "prompt hook adds no context" || no "prompt hook printed: $out"
seen | grep -q 'pode sim' && ok "reply to a pending question recorded" || no "reply not recorded"
seen | grep -q compact && no "slash command recorded as a reply" || ok "slash command not recorded"
echo '{"task_id":"a","stage":"sent"}' | $ST save >/dev/null; seen | grep -q 'pode sim' && ok "reply kept while the question is still pending" || no "reply lost by an unrelated save"
echo '{"task_id":"a","pending_decision":null,"decisions":["sim"]}' | $ST save >/dev/null; [ -z "$(seen)" ] && ok "reply cleared once the decision is saved" || no "reply survives the answer"
prompt 'outra coisa'; [ -z "$(seen)" ] && ok "prompt without a pending question not recorded" || no "prompt recorded"

# a checkpoint saved before `upstream` existed still records the push
git push -q -u origin feat 2>/dev/null; echo '{"task_id":"a","pending_decision":null}' | $ST save >/dev/null
python3 - <<'PY'
import json
s=json.load(open(".xtack/state.json")); del s["active"]["disk"]["upstream"]; json.dump(s,open(".xtack/state.json","w"))
PY
git commit -q --allow-empty -m third; git push -q; tool 'git push'
seen | grep -q '^pushed origin/feat' && ok "push recorded on a checkpoint without upstream" || no "push lost on an old checkpoint"

# a branch pushed without -u has no upstream: the push shows in origin/<branch>
git switch -q -c nou; echo '{"task_id":"a","stage":"sent"}' | $ST save >/dev/null
git commit -q --allow-empty -m nou; git push -q origin nou 2>/dev/null; tool 'git push origin nou'
seen | grep -q '^pushed origin/nou' && ok "push recorded on a branch with no upstream" || no "push lost without upstream"

# only a real invocation is a PR write: a mention in quotes, a grep pattern, a comment, or a heredoc is not
cd "$A"
H="$H" A="$A" python3 - <<'PY' || fail=1
import json, os, subprocess, sys
a, hook = os.environ["A"], os.environ["H"].split()
def recorded(cmd):
    p = a + "/.xtack/state.json"
    s = json.load(open(p)); s["active"]["observed"] = []; json.dump(s, open(p, "w"))
    subprocess.run(hook, input=json.dumps({"hook_event_name": "PostToolUse", "cwd": a, "tool_name": "Bash", "tool_input": {"command": cmd}}), text=True, check=True)
    return [o["kind"] for o in json.load(open(p))["active"]["observed"] if o["kind"] == "pr"]
mention = ['echo "run gh pr edit 5"', "echo gh pr edit", "grep -rn 'gh pr edit' .", "ls # gh pr edit 5",
           "# x; gh pr edit 5\nls", "cat <<'EOF'\ngh pr edit 5\nEOF", "git commit -m 'gh pr create && gh api -X PATCH repos/o/r/pulls/5'",
           "gh pr view 5", "gh api repos/o/r/pulls/5", "gh api -X GET repos/o/r/pulls -f state=open",
           "gh api -X PATCH repos/o/r/issues/5 -f body=pulls/5", "printf 'git push; git commit'"]
real = ["gh pr edit 5 --body x", "gh pr create --fill", "cd /x && gh pr comment 5 -b ok", "ls # note\ngh pr edit 5",
        "GH_TOKEN=x gh pr ready 5", "if true; then gh pr edit 5; fi", "timeout 60 gh pr edit 5", "gh -R o/r pr edit 5",
        "gh api -X PATCH 'repos/{owner}/{repo}/pulls/5' -F body=@b.md", "gh api repos/o/r/pulls/5 --method=PUT",
        "gh api -XPOST repos/o/r/pulls", "gh api repos/o/r/pulls -f title=t"]
bad = [f"mention recorded: {c!r}" for c in mention if recorded(c)] + [f"invocation missed: {c!r}" for c in real if not recorded(c)]
print("\n".join("FAIL: " + b for b in bad) or f"ok: {len(mention)} mentions ignored, {len(real)} invocations recorded")
sys.exit(bool(bad))
PY
# the git guard reads the same commands: a trailing comment must not hide the next line
guard() { python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$1" | python3 -I "$here/../../../hooks/no-history-rewrite.py" >/dev/null 2>&1; }
guard $'ls # note\ngit push --force'; [ $? -eq 2 ] && ok "force push after a comment line is blocked" || no "force push after a comment passes"
guard $'echo "a # b" # git push --force\nls'; [ $? -eq 0 ] && ok "force push inside a comment passes" || no "comment blocked"

exit $fail
