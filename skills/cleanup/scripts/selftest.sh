#!/usr/bin/env bash
# Self-test for cleanup.py on two different stacks, with stub `docker` and `supabase`
# commands that log their calls. Run: skills/cleanup/scripts/selftest.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d "${TMPDIR:-/tmp}/xtack-cleanup-selftest-XXXXXX")
trap 'kill $(cat "$W"/pids 2>/dev/null) 2>/dev/null || true; rm -rf "$W"' EXIT
mkdir -p "$W/bin"
cat >"$W/bin/docker" <<'STUB'
#!/usr/bin/env bash
echo "docker $*" >>"$STUBLOG"
case "$*" in
  "compose -f "*" config "*) echo '{"name":"pgproj"}' ;;
  "compose -f "*" down "*) touch "$STUBLOG.down" ;;
  "ps -a --filter "*" -q") [ -e "$STUBLOG.down" ] || echo abc123 ;;
  "ps -a "*) [ -e "$STUBLOG.down" ] || printf 'pgproj-db-1\tUp\n' ;;
  "volume ls "*) [ -e "$STUBLOG.down" ] || echo pgproj_data ;;
esac
STUB
printf '#!/usr/bin/env bash\necho "supabase $*" >>"$STUBLOG"\n' >"$W/bin/supabase"
chmod +x "$W/bin/"*
export PATH="$W/bin:$PATH" STUBLOG="$W/calls.log" TMPDIR="$W"
fail=0; ok() { echo "ok: $1"; }; no() { echo "FAIL: $1"; fail=1; }

mkrepo() { # mkrepo <dir>
  git init -q -b main "$1.origin" --bare; git init -q -b main "$1"; cd "$1"
  git config user.email t@t; git config user.name t
  git commit -q --allow-empty -m init; git remote add origin "$1.origin"; git push -q origin main
  git remote set-head origin main >/dev/null
}

# Stack A: a node project with a compose database
mkrepo "$W/appA"; cd "$W/appA"
echo '{}' >package.json; printf 'services:\n  db:\n    image: x\n' >docker-compose.yml
(exec -a node sleep 300 & echo $! >>"$W/pids"); sleep 0.3
git branch merged-feature; git switch -q -c wip-feature; echo x >f; git add f; git commit -q -m wip; git switch -q main
git worktree add -q "$W/wt-clean" -b wt-clean-b; git worktree add -q "$W/wt-dirty" -b wt-dirty-b; echo d >"$W/wt-dirty/new"; git -C "$W/wt-dirty" add new
mkdir "$W/xtack-feature-aaaaaa"
out=$(python3 "$here/cleanup.py" report); echo "$out" | grep -q 'package.json' && ok "A: node marker found" || no "A: marker"
echo "$out" | grep -q 'compose docker-compose.yml' && ok "A: compose found" || no "A: compose"
pid=$(head -1 "$W/pids")
echo "$out" | grep -q "^  $pid	node" && ok "A: project node process listed" || no "A: process listed"
python3 "$here/cleanup.py" apply --kill 1 | grep -q 'skip pid 1' && ok "A: foreign pid refused" || no "A: foreign pid"
python3 "$here/cleanup.py" apply --kill "$pid" >/dev/null; sleep 0.3
kill -0 "$pid" 2>/dev/null && no "A: pid still alive" || ok "A: pid killed"
python3 "$here/cleanup.py" apply --stop-compose docker-compose.yml | grep -q 'left: 0 containers, 0 volumes' && ok "A: compose down confirmed empty" || no "A: compose down"
grep -q 'down --volumes --remove-orphans' "$W/calls.log" && ok "A: down used --volumes --remove-orphans" || no "A: flags"
python3 "$here/cleanup.py" apply --stop-cmd 'rm -rf /' | grep -q skip && ok "A: arbitrary command refused" || no "A: arbitrary cmd"
res=$(python3 "$here/cleanup.py" apply --remove-worktree "$W/wt-clean" --remove-worktree "$W/wt-dirty" || true)
[ ! -d "$W/wt-clean" ] && ok "A: clean worktree removed" || no "A: clean worktree"
[ -d "$W/wt-dirty" ] && ok "A: dirty worktree kept (no --force)" || no "A: dirty worktree removed"
git branch -D wt-clean-b >/dev/null 2>&1 || true
git worktree remove --force "$W/wt-dirty" >/dev/null 2>&1 || true
python3 "$here/cleanup.py" apply --delete-merged | tee "$W/br.txt" >/dev/null
git rev-parse --verify -q merged-feature >/dev/null && no "A: merged branch kept" || ok "A: merged branch deleted with -d"
git rev-parse --verify -q wip-feature >/dev/null && ok "A: unmerged branch kept" || no "A: unmerged branch deleted"
python3 "$here/cleanup.py" apply --remove-tmp "$W/xtack-feature-aaaaaa" >/dev/null; [ ! -d "$W/xtack-feature-aaaaaa" ] && ok "A: scratch removed" || no "A: scratch"
python3 "$here/cleanup.py" apply --remove-tmp "$W/appA" | grep -q skip && ok "A: non-xtack folder refused" || no "A: foreign folder"

# Stack B: a python project with a dedicated-CLI local stack, no compose
: >"$W/calls.log"; rm -f "$W/calls.log.down"
mkrepo "$W/appB"; cd "$W/appB"; : >pyproject.toml; mkdir supabase; : >supabase/config.toml
out=$(python3 "$here/cleanup.py" report)
echo "$out" | grep -q 'pyproject.toml' && ok "B: python marker found" || no "B: marker"
echo "$out" | grep -q 'compose' && no "B: compose invented" || ok "B: no compose listed"
python3 "$here/cleanup.py" apply --stop-cmd 'supabase stop --no-backup' >/dev/null
grep -q '^supabase stop --no-backup' "$W/calls.log" && ok "B: dedicated stop command ran" || no "B: stop cmd"
grep -q '^docker' "$W/calls.log" && no "B: docker touched without compose" || ok "B: docker untouched"

# Stack C: nothing recognizable
mkrepo "$W/appC"; cd "$W/appC"; : >Procfile
python3 "$here/cleanup.py" report | grep -q 'stack not recognizable' && ok "C: unknown stack -> list and ask" || no "C: unknown"

! grep -qE 'pkill|branch -D|--force|migrate reset|db:drop|downgrade' "$here/cleanup.py" && ok "script has no forbidden command" || no "forbidden command in script"
exit $fail
