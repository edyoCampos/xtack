#!/usr/bin/env python3
"""Run state for /xtack: `.xtack/state.json` at the repository root.

  state.py save [--root DIR] < patch.json   merge a patch into the active task
  state.py show [--root DIR]                print the resume text
  state.py check [--root DIR]               exit 1 when the active task is stale
  state.py pause [--root DIR]               move the active task to `paused`
  state.py resume TASK_ID [--root DIR]      swap a paused task back to active

The file survives /clear, /compact, a new session, and a reboot, because it lives in
the project and not in a temp directory. Writes are atomic: temp file in the same
folder, fsync, rename (the same pattern as a park/snapshot of an agent loop).
`decisions` and `skills_run` append; every other patch key replaces. The script adds
`updated_at`, `branch`, `disk`, and `files_changed` (unless the patch gives them).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

STAGES = ["framing", "planning", "plan-stop", "implementing", "send-stop", "sent", "done"]
EARLY = {"framing", "planning", "plan-stop"}
APPEND = {"decisions", "skills_run"}
KEYS = {
    "task_id", "playbook", "stage", "plan", "pending_decision", "decisions", "assumptions",
    "skills_run", "files_changed", "next_steps", "scratch", "notes",
}
PENDING_KEYS = {"type", "offered", "question", "awaiting"}


def git(root: Path, *args: str) -> str:
    r = subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def find_root(arg: str | None) -> Path:
    start = Path(arg or os.getcwd()).resolve()
    top = git(start, "rev-parse", "--show-toplevel")
    return Path(top) if top else start


def base_ref(root: Path) -> str:
    head = git(root, "symbolic-ref", "--short", "refs/remotes/origin/HEAD")
    return head or ""


def disk(root: Path) -> dict:
    status = git(root, "status", "--porcelain")
    base = base_ref(root)
    ahead = git(root, "rev-list", "--count", f"{base}..HEAD") if base else ""
    return {
        "head": git(root, "rev-parse", "--short", "HEAD"),
        "ahead": int(ahead) if ahead.isdigit() else None,
        "dirty": len([l for l in status.splitlines() if l]),
        "hash": hashlib.sha1((git(root, "rev-parse", "HEAD") + "\n" + status).encode()).hexdigest()[:12],
    }


def changed_files(root: Path) -> list[str]:
    base = base_ref(root)
    names: set[str] = set()
    if base:
        mb = git(root, "merge-base", base, "HEAD")
        if mb:
            names |= set(git(root, "diff", "--name-only", mb).splitlines())
    for line in git(root, "status", "--porcelain").splitlines():
        names.add(line[3:].split(" -> ")[-1])
    return sorted(n for n in names if n and not n.startswith(".xtack/"))


def state_path(root: Path) -> Path:
    return root / ".xtack" / "state.json"


def load(root: Path) -> dict:
    p = state_path(root)
    if p.exists():
        return json.loads(p.read_text())
    return {"version": 1, "active": None, "paused": []}


def exclude_from_git(root: Path) -> None:
    ex = git(root, "rev-parse", "--git-path", "info/exclude")
    if not ex:
        return
    path = Path(ex) if os.path.isabs(ex) else root / ex
    path.parent.mkdir(parents=True, exist_ok=True)
    text = path.read_text() if path.exists() else ""
    if ".xtack/" not in text.splitlines():
        path.write_text(text + ("" if text.endswith("\n") or not text else "\n") + ".xtack/\n")


def write(root: Path, state: dict) -> None:
    p = state_path(root)
    p.parent.mkdir(parents=True, exist_ok=True)
    exclude_from_git(root)
    fd, tmp = tempfile.mkstemp(dir=p.parent, prefix=".state-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(state, f, indent=2, ensure_ascii=False)
            f.write("\n")
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, p)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise
    dfd = os.open(p.parent, os.O_RDONLY)
    try:
        os.fsync(dfd)
    finally:
        os.close(dfd)


def validate(patch: dict) -> None:
    bad = set(patch) - KEYS
    if bad:
        raise SystemExit(f"unknown keys: {sorted(bad)}; allowed: {sorted(KEYS)}")
    if "stage" in patch and patch["stage"] not in STAGES:
        raise SystemExit(f"stage must be one of {STAGES}")
    pd = patch.get("pending_decision")
    if pd is not None and "pending_decision" in patch:
        if set(pd) != PENDING_KEYS or pd["awaiting"] not in {"operator", "agent"} or not pd["question"]:
            raise SystemExit(f"pending_decision needs exactly {sorted(PENDING_KEYS)}, a question, and awaiting operator|agent")
    for k in APPEND:
        if k in patch and not isinstance(patch[k], list):
            raise SystemExit(f"{k} must be a list of entries to append")


def cmd_save(root: Path) -> None:
    patch = json.load(sys.stdin)
    validate(patch)
    state = load(root)
    task = state["active"]
    wanted = patch.get("task_id")
    if wanted and task and task["task_id"] != wanted:
        task["updated_at"] = now()
        state["paused"] = [t for t in state["paused"] if t["task_id"] != task["task_id"]] + [task]
        task = next((t for t in state["paused"] if t["task_id"] == wanted), None)
        state["paused"] = [t for t in state["paused"] if t["task_id"] != wanted]
    if task is None:
        if not wanted or "playbook" not in patch:
            raise SystemExit("a new task needs task_id and playbook")
        task = {"task_id": wanted, "decisions": [], "skills_run": [], "assumptions": [], "next_steps": [], "pending_decision": None}
    for k, v in patch.items():
        task[k] = task.get(k, []) + v if k in APPEND else v
    task["branch"] = git(root, "branch", "--show-current")
    task["disk"] = disk(root)
    if "files_changed" not in patch:
        task["files_changed"] = changed_files(root)
    task["updated_at"] = now()
    state["active"] = task
    write(root, state)
    print(f"saved {task['task_id']} stage={task.get('stage')} pending={'yes' if task['pending_decision'] else 'no'} -> {state_path(root)}")


def now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def stale(root: Path, state: dict) -> str:
    task = state.get("active")
    if not task or task.get("stage") == "done":
        return ""
    if disk(root)["hash"] != task.get("disk", {}).get("hash"):
        return "the branch or the working tree changed after the last checkpoint"
    return ""


def cmd_show(root: Path) -> None:
    if not state_path(root).exists():
        return
    state = load(root)
    out = []
    task = state.get("active")
    if task and task.get("stage") != "done":
        d, now_d = task.get("disk", {}), disk(root)
        plan = task.get("plan")
        out.append(f"xtack checkpoint: task {task['task_id']} ({task['playbook']}), stage {task['stage']}, saved {task['updated_at']}.")
        if plan:
            out.append(f"Plan: {plan} ({'on disk' if (root / plan).exists() or Path(plan).exists() else 'MISSING'}).")
        out.append(f"Disk: branch {task.get('branch') or '?'}, HEAD {now_d['head']} (saved {d.get('head')}), {now_d['dirty']} dirty, {'?' if now_d['ahead'] is None else now_d['ahead']} ahead of base.")
        why = stale(root, state)
        if why:
            out.append(f"STALE: {why}. Work after the checkpoint is not recorded; read git log and git status before you trust the stage.")
        if task["stage"] in EARLY and ((now_d["ahead"] or 0) > 0 or now_d["dirty"] > 0) and why:
            out.append("MISMATCH: the stage says no code was changed, and the disk shows changes. Ask the operator which is true.")
        for s in task.get("skills_run", []):
            out.append(f"Already run, do not rerun: {s.get('skill')} ({s.get('at', '')}): {s.get('summary', '')} -> {s.get('findings', 'no file')}")
        for dec in task.get("decisions", []):
            out.append(f"Decided: {dec}")
        pd = task.get("pending_decision")
        if pd:
            out.append(f"PENDING DECISION, awaiting {pd['awaiting']} ({pd['type']}): {pd['question']}")
            out.append(f"Offered: {', '.join(pd['offered'])}.")
            out.append("Resume rule: ask this question again, in these words, and wait. Do not replan and do not start the implementation.")
        elif task.get("next_steps"):
            out.append("Next steps: " + "; ".join(task["next_steps"]))
        if task.get("scratch"):
            out.append(f"Scratch directory (may be gone): {task['scratch']}")
    for t in state.get("paused", []):
        out.append(f"Paused task {t['task_id']} ({t['playbook']}, stage {t['stage']}): resume with state.py resume {t['task_id']}.")
    print("\n".join(out))


def cmd_check(root: Path) -> None:
    why = stale(root, load(root))
    if why:
        print(why)
        sys.exit(1)


def cmd_pause(root: Path) -> None:
    state = load(root)
    if state["active"]:
        state["paused"].append(state["active"])
        state["active"] = None
        write(root, state)


def cmd_resume(root: Path, task_id: str) -> None:
    state = load(root)
    hit = [t for t in state["paused"] if t["task_id"] == task_id]
    if not hit:
        raise SystemExit(f"no paused task {task_id}")
    if state["active"]:
        state["paused"].append(state["active"])
    state["paused"] = [t for t in state["paused"] if t["task_id"] != task_id]
    state["active"] = hit[0]
    write(root, state)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["save", "show", "check", "pause", "resume"])
    ap.add_argument("task_id", nargs="?")
    ap.add_argument("--root")
    a = ap.parse_args()
    root = find_root(a.root)
    {"save": cmd_save, "show": cmd_show, "check": cmd_check, "pause": cmd_pause}.get(a.cmd, lambda r: cmd_resume(r, a.task_id or ""))(root)


if __name__ == "__main__":
    main()
