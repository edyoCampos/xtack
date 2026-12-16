#!/usr/bin/env python3
"""Run state for /xtack: `.xtack/state.json` at the repository root.

  state.py save [--root DIR] < patch.json   merge a patch into the active task
  state.py show [--root DIR]                print the resume text
  state.py check [--root DIR]               exit 1 when the active task is stale
  state.py pause [--root DIR]               move the active task to `paused`
  state.py resume TASK_ID [--root DIR]      swap a paused task back to active
  state.py observe [--root DIR] < ev   record what a hook saw, without refreshing the checkpoint
  state.py warn [--root DIR] < text         leave a one-time warning for the next SessionStart

The file survives /clear, /compact, a new session, and a reboot, because it lives in
the project and not in a temp directory. Writes are atomic: temp file in the same
folder, fsync, rename (the same pattern as a park/snapshot of an agent loop).
`decisions` and `skills_run` append; every other patch key replaces. The script adds
`updated_at`, `branch`, `disk`, and `files_changed` (unless the patch gives them).
"""
from __future__ import annotations

import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

STAGES = ["framing", "planning", "plan-stop", "implementing", "send-stop", "sent", "done"]
EARLY = {"framing", "planning", "plan-stop"}
APPEND = {"decisions", "skills_run"}
# A hook's stdout over the limit goes to a file and SessionStart context gets only a 2,000-character
# preview, with no request to the model to read the file (https://code.claude.com/docs/en/hooks).
# `show` stays under that preview and prints the pending question first. PreCompact would accept
# up to 10,000, but it keeps the same 1,900: one limit, one code path. The pending question is
# first, so it survives, and what the cut drops is in .xtack/state.json.
SHOW_LIMIT = 1900
RECENT_DECISIONS = 5
RECENT_OBSERVED = 4
KEYS = {
    "task_id", "playbook", "stage", "plan", "pending_decision", "decisions", "assumptions",
    "skills_run", "files_changed", "next_steps", "scratch", "notes",
}
MAX_OBSERVED = 10
PR_WRITE = re.compile(r"\bgh\s+pr\s+(create|edit|ready|comment|review)\b|\bgh\s+api\b(?=[^;&|]*\bpulls\b)(?=[^;&|]*\s(-X\s*|--method[= ])(PATCH|POST)\b)")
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


def fingerprint(root: Path, status: str) -> str:
    """HEAD, the status, the content of tracked edits, and the size and mtime of untracked files."""
    h = hashlib.sha1()
    h.update(git(root, "rev-parse", "HEAD").encode())
    h.update(status.encode())
    h.update(git(root, "diff", "HEAD").encode())
    for name in git(root, "ls-files", "-o", "--exclude-standard").splitlines():
        try:
            st = (root / name).stat()
            h.update(f"{name}:{st.st_size}:{st.st_mtime_ns}".encode())
        except OSError:
            pass
    return h.hexdigest()[:12]


def remote_ref(root: Path) -> str:
    """The branch's upstream, or origin/<branch>: a push without -u sets no upstream."""
    up = git(root, "rev-parse", "--abbrev-ref", "@{upstream}")
    branch = git(root, "branch", "--show-current")
    return up or (f"origin/{branch}" if branch else "")


def pushed_sha(root: Path) -> str:
    ref = remote_ref(root)
    return git(root, "rev-parse", "--verify", "--short", f"refs/remotes/{ref}") if ref else ""


def disk(root: Path) -> dict:
    status = git(root, "status", "--porcelain")
    base = base_ref(root)
    ahead = git(root, "rev-list", "--count", f"{base}..HEAD") if base else ""
    return {
        "head": git(root, "rev-parse", "--short", "HEAD"),
        "upstream": pushed_sha(root),
        "ahead": int(ahead) if ahead.isdigit() else None,
        "dirty": len([l for l in status.splitlines() if l]),
        "hash": fingerprint(root, status),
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


class Corrupt(Exception):
    pass


def load(root: Path) -> dict:
    p = state_path(root)
    if p.exists():
        try:
            data = json.loads(p.read_text())
            if not isinstance(data, dict) or "active" not in data or "paused" not in data:
                raise ValueError("missing active or paused")
            return data
        except ValueError as e:
            raise Corrupt(f"{p} is corrupt ({e})") from e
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


@contextlib.contextmanager
def locked(root: Path):
    """One writer at a time per checkout: read, change, and write happen under this lock."""
    d = root / ".xtack"
    d.mkdir(parents=True, exist_ok=True)
    with open(d / ".lock", "w") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        yield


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
    if not isinstance(patch.get("task_id"), str) or not patch["task_id"]:
        raise SystemExit("every save names its task_id, so a save never lands on another session's task")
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
    pd = patch.get("pending_decision")
    if pd and not (isinstance(pd["offered"], list) and all(isinstance(x, str) for x in pd["offered"]) and all(isinstance(pd[k], str) for k in ("type", "question", "awaiting"))):
        raise SystemExit("pending_decision: type, question, awaiting are strings and offered is a list of strings")
    for s in patch.get("skills_run", []):
        if not (isinstance(s, dict) and all(isinstance(s.get(k), str) and s[k] for k in ("skill", "summary", "findings"))):
            raise SystemExit("skills_run entries are objects with the string keys skill, summary, and findings (the path of the findings file)")
    if not all(isinstance(d, str) for d in patch.get("decisions", [])):
        raise SystemExit("decisions entries are strings")
    for k in ("assumptions", "next_steps", "files_changed"):
        if k in patch and not (isinstance(patch[k], list) and all(isinstance(x, str) for x in patch[k])):
            raise SystemExit(f"{k} is a list of strings")


def cmd_save(root: Path) -> None:
    patch = json.load(sys.stdin)
    validate(patch)
    with locked(root):
        save_locked(root, patch)


def save_locked(root: Path, patch: dict) -> None:
    exclude_from_git(root)
    try:
        state = load(root)
    except Corrupt as e:
        aside = state_path(root).with_name(f"state.json.corrupt-{now()}")
        state_path(root).rename(aside)
        print(f"WARNING: {e}; moved aside to {aside}", file=sys.stderr)
        state = load(root)
    task = state["active"]
    wanted = patch.get("task_id")
    if task and task["task_id"] != wanted:
        task["updated_at"] = now()
        if task.get("stage") != "done":
            state["paused"].append(task)
        task = None
    if task is None:
        task = next((t for t in state["paused"] if t["task_id"] == wanted), None)
        state["paused"] = [t for t in state["paused"] if t["task_id"] != wanted]
    if task is None:
        if "playbook" not in patch or "stage" not in patch:
            raise SystemExit("a new task needs task_id, playbook, and stage")
        task = {"task_id": wanted, "decisions": [], "skills_run": [], "assumptions": [], "next_steps": [], "pending_decision": None}
    if patch.get("stage") == "done" and task.get("stage") == "implementing":
        raise SystemExit("implementing cannot go straight to done: save stage send-stop first and show the operator the result, also when there is nothing to send")
    asked = task.get("pending_decision")
    for k, v in patch.items():
        task[k] = task.get(k, []) + v if k in APPEND else v
    # The checkpoint supersedes what the hooks observed. A reply stays while its question is still pending.
    task["observed"] = [o for o in task.get("observed", []) if o["kind"] == "reply" and asked and task.get("pending_decision") == asked]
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
    saved, now = task.get("branch"), git(root, "branch", "--show-current")
    if saved is not None and saved != now:
        return f"the branch changed after the last checkpoint (saved on {saved or 'a detached HEAD'}, now on {now or 'a detached HEAD'})"
    if disk(root)["hash"] != task.get("disk", {}).get("hash"):
        return "the branch or the working tree changed after the last checkpoint"
    return ""


def cmd_show(root: Path) -> None:
    if not state_path(root).exists():
        return
    try:
        state = load(root)
    except Corrupt as e:
        print(f"WARNING: {e}. The pending decision and the run state are not readable. Read the cleared session with /resume, then save a new checkpoint.")
        return
    out = []
    task = state.get("active")
    if task and task.get("stage") != "done":
        d, now_d = task.get("disk", {}), disk(root)
        plan = task.get("plan")
        out.append(f"xtack checkpoint: task {task['task_id']} ({task['playbook']}), stage {task['stage']}, saved {task['updated_at']}.")
        pd = task.get("pending_decision")
        if pd:
            out.append(f"PENDING DECISION, awaiting {pd['awaiting']} ({pd['type']}): {pd['question']}")
            out.append(f"Offered: {', '.join(pd['offered'])}.")
            out.append("Resume rule: ask this question again, in these words, and wait. Do not replan and do not start the implementation.")
        if plan:
            out.append(f"Plan: {plan} ({'on disk' if (root / plan).exists() or Path(plan).exists() else 'MISSING'}).")
        out.append(f"Disk: branch {git(root, 'branch', '--show-current') or '?'}, HEAD {now_d['head']} (saved {d.get('head')}), {now_d['dirty']} dirty, {'?' if now_d['ahead'] is None else now_d['ahead']} ahead of base.")
        why = stale(root, state)
        if why:
            out.append(f"STALE: {why}. Work after the checkpoint is not recorded; read git log and git status before you trust the stage.")
        if task["stage"] in EARLY and ((now_d["ahead"] or 0) > 0 or now_d["dirty"] > 0) and why:
            out.append("MISMATCH: the stage says no code was changed, and the disk shows changes. Ask the operator which is true.")
        for s in task.get("skills_run", []):
            out.append(f"Already run, do not rerun: {s.get('skill')} ({s.get('at', '')}): {s.get('summary', '')} -> {s.get('findings', 'no file')}")
        for o in task.get("observed", [])[-RECENT_OBSERVED:]:
            out.append(f"Observed after the checkpoint (hook): {o['what']}")
        decisions = task.get("decisions", [])
        if len(decisions) > RECENT_DECISIONS:
            out.append(f"({len(decisions) - RECENT_DECISIONS} earlier decisions are in .xtack/state.json)")
        for dec in decisions[-RECENT_DECISIONS:]:
            out.append(f"Decided: {dec}")
        if not pd and task.get("next_steps"):
            out.append("Next steps: " + "; ".join(task["next_steps"]))
        if task.get("scratch"):
            out.append(f"Scratch directory (may be gone): {task['scratch']}")
    for t in state.get("paused", []):
        out.append(f"Paused task {t['task_id']} ({t['playbook']}, stage {t['stage']}): resume with state.py resume {t['task_id']}.")
    text = "\n".join(out)
    if len(text) > SHOW_LIMIT:
        text = text[:SHOW_LIMIT] + "\n[cut: read .xtack/state.json for the rest]"
    print(text)


def cmd_check(root: Path) -> None:
    try:
        why = stale(root, load(root))
    except Corrupt as e:
        print(f"{e}; save a new checkpoint")
        sys.exit(2)
    if why:
        print(why)
        sys.exit(1)


def cmd_observe(root: Path) -> None:
    """Record facts a hook can see: {"command": ...} after a tool call, or {"prompt": ...}.

    Only `observed` changes. `disk` and `updated_at` stay, so the checkpoint still reads as
    stale: a fact is not a decision, and only the model's save records what it means.
    """
    ev = json.load(sys.stdin)
    if not state_path(root).exists():
        return
    with locked(root):
        state = load(root)
        task = state.get("active")
        if not task or task.get("stage") == "done":
            return
        seen = task.get("observed", [])

        def last(kind: str, default: str) -> str:
            return next((o["value"] for o in reversed(seen) if o["kind"] == kind), default)

        new: list[tuple[str, str, str]] = []
        if "prompt" in ev:
            text = " ".join(ev["prompt"].split())
            if task.get("pending_decision") and text and not text.startswith(("/", "<")):
                new.append(("reply", text[:200], f"prompt while the question was pending: {text[:200]}"))
        else:
            d = task.get("disk", {})
            head = git(root, "rev-parse", "--short", "HEAD")
            branch = git(root, "branch", "--show-current")
            upstream = pushed_sha(root)
            if branch != last("branch", task.get("branch", branch)):
                new.append(("branch", branch, f"branch changed to {branch or 'a detached HEAD'}"))
            if head != last("commit", d.get("head", head)):
                new.append(("commit", head, f"commit {head} {git(root, 'log', '-1', '--format=%s')[:80]}"))
            if upstream and upstream == head and upstream != last("push", d.get("upstream", "")):
                new.append(("push", upstream, f"pushed {remote_ref(root)} at {upstream}"))
            cmd = ev.get("command", "")
            if PR_WRITE.search(cmd):
                new.append(("pr", "", f"PR write command ran: {' '.join(cmd.split())[:100]}"))
        if new:
            task["observed"] = (seen + [{"kind": k, "value": v, "what": w, "at": now()} for k, v, w in new])[-MAX_OBSERVED:]
            write(root, state)


def cmd_warn(root: Path) -> None:
    """Write `.xtack/warn` (read once by the SessionStart hook), with `.xtack/` kept out of git."""
    exclude_from_git(root)
    w = root / ".xtack" / "warn"
    w.parent.mkdir(parents=True, exist_ok=True)
    w.write_text(sys.stdin.read().strip() + "\n")


def cmd_pause(root: Path) -> None:
    with locked(root):
        pause_locked(root)


def pause_locked(root: Path) -> None:
    state = load(root)
    if state["active"]:
        if state["active"].get("stage") != "done":
            state["paused"].append(state["active"])
        state["active"] = None
        write(root, state)


def cmd_resume(root: Path, task_id: str) -> None:
    with locked(root):
        resume_locked(root, task_id)


def resume_locked(root: Path, task_id: str) -> None:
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
    ap.add_argument("cmd", choices=["save", "show", "check", "pause", "resume", "warn", "observe"])
    ap.add_argument("task_id", nargs="?")
    ap.add_argument("--root")
    a = ap.parse_args()
    root = find_root(a.root)
    {"save": cmd_save, "show": cmd_show, "check": cmd_check, "pause": cmd_pause, "warn": cmd_warn, "observe": cmd_observe}.get(a.cmd, lambda r: cmd_resume(r, a.task_id or ""))(root)


if __name__ == "__main__":
    main()
