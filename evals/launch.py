"""Run an eval iteration: python3 evals/launch.py <iteration-dir> [eval-name ...]

Baseline arms run first with xtack unlinked, then xtack is relinked and the
skill arms run. Arms in one batch run in parallel.
"""
import json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

root = Path(__file__).resolve().parent.parent
it = Path(sys.argv[1]).resolve()
only = set(sys.argv[2:])
evals = [e for e in json.load(open(root / "evals/evals.json"))["evals"] if not only or e["name"] in only]
baseline, skill = [], []
for e in evals:
    d = it / e["name"]
    d.mkdir(parents=True, exist_ok=True)
    json.dump({"eval_id": e["id"], "eval_name": e["name"], "prompt": e["prompt"], "assertions": e["assertions"]},
              open(d / "eval_metadata.json", "w"), indent=2, ensure_ascii=False)
    baseline.append((e["name"], "without_skill", e["fixture"], e.get("baseline_prompt", e["prompt"])))
    skill.append((e["name"], "with_skill", e["fixture"], e["prompt"]))
    for arm in e.get("extra_arms", []):
        skill.append((e["name"], arm, e["fixture"], e["prompt"]))

def run(job):
    r = subprocess.run([str(root / "evals/run.sh"), str(it), *job], capture_output=True, text=True)
    print(r.stdout.strip() or r.stderr.strip()[-300:], flush=True)

def batch(jobs):
    with ThreadPoolExecutor(max_workers=len(jobs) or 1) as pool:
        list(pool.map(run, jobs))

subprocess.run([str(root / "link.sh"), "--remove"], check=True)
try:
    batch(baseline)
finally:
    subprocess.run([str(root / "link.sh")], check=True, stdout=subprocess.DEVNULL)
batch(skill)
print("ALL-DONE")
