#!/usr/bin/env bash
# Run one eval arm: run.sh <iteration-dir> <eval-name> <arm> <fixture> <prompt>
# The run happens in a neutral temp folder so the path does not leak the task.
# Baseline arms are run with xtack unlinked (./link.sh --remove), see evals/launch.py.
set -u
it=$1 name=$2 arm=$3 fixture=$4 prompt=$5
root=$(cd "$(dirname "$0")/.." && pwd)
out="$it/$name/$arm"
rm -rf "$out"; mkdir -p "$out/outputs"
work=$(mktemp -d "${EVAL_TMP:-/tmp}/w.XXXXXX")
cp -r "$root/.workspace/fixtures/$fixture" "$work/$fixture"
envs=()
[[ "$arm" == with_skill_haiku_agents* ]] && envs=(CLAUDE_CODE_SUBAGENT_MODEL=haiku CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1)
start=$(date +%s)
( cd "$work/$fixture" && env "${envs[@]}" timeout 1500 claude -p --permission-mode auto --output-format stream-json --verbose "$prompt" < /dev/null > "$out/transcript.jsonl" 2> "$out/stderr.log" ); rc=$?
end=$(date +%s)
mv "$work/$fixture" "$out/repo"; rmdir "$work"
( cd "$out/repo" && git add -A >/dev/null 2>&1 && git diff --cached HEAD > "$out/outputs/diff.patch" )
python3 -I "$root/evals/summarize.py" "$out" "$start" "$end" "$rc"
echo "done $name/$arm"
