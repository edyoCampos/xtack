#!/usr/bin/env python3
"""Clean up what a long /xtack run leaves behind, for any stack.

  cleanup.py discover [--root DIR]     step 0: what the project uses
  cleanup.py report   [--root DIR]     everything that is a candidate, changes nothing
  cleanup.py apply [--root DIR] [--kill PID ...] [--stop-compose FILE ...] [--stop-cmd 'CMD' ...]
                   [--remove-worktree PATH ...] [--delete-merged] [--remove-tmp PATH ...]
                   [--started FILE] [--discard-data] [--tmp-root DIR ...]

Nothing is removed unless an apply flag names it. No stack is known to this code: the
markers, process names, and stop commands come from references/stacks.tsv, and a marker
that is not in that table is listed as unknown. Never done: kill by name, force-delete
a branch, force-remove a worktree, reset a database.
"""
from __future__ import annotations

import argparse
import fnmatch
import glob
import os
import shlex
import subprocess
import sys
from pathlib import Path

TSV = Path(__file__).resolve().parent.parent / "references" / "stacks.tsv"
PROTECTED = {"main", "master", "develop"}


def sh(args: list[str], cwd: Path | None = None) -> tuple[int, str]:
    try:
        r = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as e:
        return 127, str(e)
    return r.returncode, (r.stdout + r.stderr).strip()


def table() -> list[tuple[str, str, str]]:
    rows = []
    for line in TSV.read_text().splitlines():
        if line and not line.startswith("#"):
            c = line.split("\t")
            rows.append((c[0], c[1], c[2]))
    return rows


def root_of(arg: str | None) -> Path:
    rc, out = sh(["git", "rev-parse", "--show-toplevel"], Path(arg or "."))
    return Path(out) if rc == 0 else Path(arg or ".").resolve()


def discover(root: Path) -> dict:
    found = {"markers": [], "runtime_names": set(), "compose": [], "stop": [], "discard": [], "docs": [], "unknown": []}
    for name in ("AGENTS.md", "CLAUDE.md", "Makefile", ".tool-versions", ".nvmrc", ".python-version"):
        if (root / name).exists():
            found["docs"].append(name)
    known = set()
    for marker, kind, value in table():
        for hit in glob.glob(str(root / marker)):
            rel = os.path.relpath(hit, root)
            known.add(rel)
            found["markers"].append(rel)
            if kind == "runtime":
                found["runtime_names"] |= set(value.split(","))
            elif kind == "compose":
                found["compose"].append(rel)
            elif kind == "stop":
                found["stop"].append((rel, value))
            elif kind == "discard":
                found["discard"].append((rel, value))
    for entry in ("Dockerfile", "Procfile", "Taskfile.yml", "justfile", "scripts"):
        if (root / entry).exists() and entry not in known:
            found["unknown"].append(entry)
    return found


def compose_project(root: Path, rel: str) -> str:
    rc, out = sh(["docker", "compose", "-f", str(root / rel), "config", "--format", "json"], root)
    if rc == 0:
        import json
        try:
            return json.loads(out).get("name", root.name)
        except ValueError:
            pass
    return root.name.lower()


def procs(root: Path, names: set[str]) -> list[tuple[int, str, str]]:
    out = []
    me = {os.getpid(), os.getppid()}
    rc, text = sh(["ps", "-eo", "pid=,ppid=,args="])
    for line in text.splitlines():
        parts = line.split(None, 2)
        if len(parts) < 3 or not parts[0].isdigit() or int(parts[0]) in me:
            continue
        pid, args = int(parts[0]), parts[2]
        prog = os.path.basename(args.split()[0])
        if not any(prog == n or (prog.startswith(n) and prog[len(n):].replace(".", "").isdigit()) for n in names):
            continue
        try:
            cwd = os.readlink(f"/proc/{pid}/cwd")
        except OSError:
            continue
        if cwd == str(root) or cwd.startswith(str(root) + os.sep):
            out.append((pid, prog, args[:100]))
    return out


def worktrees(root: Path) -> list[tuple[str, str]]:
    _, out = sh(["git", "worktree", "list", "--porcelain"], root)
    items, cur = [], {}
    for line in out.splitlines() + [""]:
        if not line:
            if cur.get("worktree"):
                items.append((cur["worktree"], cur.get("branch", "detached")))
            cur = {}
        else:
            k, _, v = line.partition(" ")
            cur[k] = v
    me = os.path.realpath(root)
    return [(p, b) for p, b in items[1:] if os.path.realpath(p) != me and not os.path.realpath(os.getcwd()).startswith(os.path.realpath(p) + os.sep) and os.path.realpath(os.getcwd()) != os.path.realpath(p)]


EXTRA_ROOTS: list[str] = []


def tmp_roots() -> list[str]:
    """Resolved temp folders: $TMPDIR (when set), /tmp, and any --tmp-root such as a session scratchpad."""
    raw = [os.environ.get("TMPDIR", ""), "/tmp", *EXTRA_ROOTS]
    return sorted({os.path.realpath(r) for r in raw if r and os.path.isabs(r) and os.path.realpath(r) != "/"})


def in_tmp(path: str) -> bool:
    real = Path(os.path.realpath(path))
    return any(real != Path(r) and real.is_relative_to(r) for r in tmp_roots())


def linked_worktree(root: Path) -> bool:
    _, g = sh(["git", "rev-parse", "--git-dir"], root)
    _, c = sh(["git", "rev-parse", "--git-common-dir"], root)
    return os.path.realpath(root / g) != os.path.realpath(root / c)


def base_branch(root: Path) -> str:
    rc, out = sh(["git", "symbolic-ref", "--short", "refs/remotes/origin/HEAD"], root)
    return out if rc == 0 else ""


def branches(root: Path) -> tuple[list[str], list[str]]:
    base = base_branch(root)
    _, cur = sh(["git", "branch", "--show-current"], root)
    _, allb = sh(["git", "for-each-ref", "--format=%(refname:short)", "refs/heads"], root)
    _, merged = sh(["git", "branch", "--merged", base, "--format=%(refname:short)"], root) if base else (1, "")
    mset = set(merged.split()) if base else set()
    skip = PROTECTED | {cur, base.split("/", 1)[-1] if base else ""}
    ok, held = [], []
    for b in allb.split():
        if b in skip:
            continue
        (ok if b in mset else held).append(b)
    return ok, held


def report(root: Path) -> None:
    d = discover(root)
    print("== step 0: stack discovery")
    print("instruction/config files:", ", ".join(d["docs"]) or "none")
    print("recognized markers:", ", ".join(d["markers"]) or "none")
    if d["unknown"]:
        print("NOT in references/stacks.tsv (list and ask):", ", ".join(d["unknown"]))
    if not d["markers"]:
        print("stack not recognizable: list what you see and ask the operator before any apply")
    print("\n== processes in the project folder (kill only the PIDs this run started)")
    for pid, prog, args in procs(root, d["runtime_names"]):
        print(f"  {pid}\t{prog}\t{args}")
    print("\n== local services")
    for rel in d["compose"]:
        name = compose_project(root, rel)
        print(f"  compose {rel} (project {name}); stop with: apply --stop-compose {rel}")
        _, c = sh(["docker", "ps", "-a", "--filter", f"label=com.docker.compose.project={name}", "--format", "{{.Names}}\t{{.Status}}"])
        print("    containers:", c.replace("\n", "; ") or "none")
    for rel, cmd in d["stop"]:
        print(f"  {rel}: stop with: apply --stop-cmd {shlex.quote(cmd)} (keeps data)")
    for rel, cmd in d["discard"]:
        print(f"  {rel}: DELETES local data: apply --stop-cmd {shlex.quote(cmd)} --discard-data, only for a service this run created")
    if d["compose"]:
        print("  --stop-compose keeps volumes. Add --discard-data to drop them too, only for a service this run created.")
    print("\n== worktrees outside the repository in a temp folder")
    for path, br in worktrees(root):
        under = in_tmp(path)
        _, dirty = sh(["git", "status", "--porcelain"], Path(path))
        print(f"  {path}\t{br}\t{'dirty, will not remove' if dirty else 'clean'}\t{'in temp' if under else 'NOT in temp, leave'}")
    ok, held = branches(root)
    print("\n== local branches")
    print("  merged into the base (apply --delete-merged runs `git branch -d`):", ", ".join(ok) or "none")
    print("  not merged, kept (ask):", ", ".join(held) or "none")
    print("\n== temp folders of xtack runs")
    for t in tmp_roots():
        for p in sorted(glob.glob(os.path.join(t, "xtack-*"))):
            print("  ", p)
    print("\n== repository files (ignored build output is normal)")
    print(sh(["git", "status", "--short", "--ignored"], root)[1] or "  clean")


def apply(root: Path, a: argparse.Namespace) -> int:
    d = discover(root)
    bad = 0
    started = set()
    if a.started and Path(a.started).exists():
        started = {int(x) for x in Path(a.started).read_text().split() if x.isdigit()}
    for pid in a.kill or []:
        listed = {p for p, _, _ in procs(root, d["runtime_names"])}
        if pid not in started:
            print(f"skip pid {pid}: not in the --started file, so this run did not record starting it")
            bad += 1
            continue
        if pid not in listed:
            print(f"skip pid {pid}: not a stack process in this project folder")
            bad += 1
            continue
        os.kill(pid, 15)
        print(f"sent SIGTERM to {pid}")
    for rel in a.stop_compose or []:
        if rel not in d["compose"]:
            print(f"skip {rel}: not a recognized compose file")
            bad += 1
            continue
        if linked_worktree(root):
            print(f"skip {rel}: this is a linked worktree, and the project's services belong to the main checkout. Run it there, or ask the operator.")
            bad += 1
            continue
        name = compose_project(root, rel)
        cmd = ["docker", "compose", "-f", str(root / rel), "down", "--remove-orphans"] + (["--volumes"] if a.discard_data else [])
        rc, out = sh(cmd, root)
        print(f"compose down {rel}: rc={rc} {out[-200:]}")
        _, c = sh(["docker", "ps", "-a", "--filter", f"label=com.docker.compose.project={name}", "-q"])
        _, v = sh(["docker", "volume", "ls", "-q", "--filter", f"label=com.docker.compose.project={name}"])
        print(f"  left: {len(c.split())} containers, {len(v.split())} volumes" + ("" if a.discard_data else " (volumes kept: no --discard-data)"))
        bad += rc != 0 or bool(c.split()) or (a.discard_data and bool(v.split()))
    for cmd in a.stop_cmd or []:
        allowed = {v for _, v in d["stop"]} | ({v for _, v in d["discard"]} if a.discard_data else set())
        if cmd not in allowed:
            print(f"skip '{cmd}': not a stop command from references/stacks.tsv for this project" + ("" if a.discard_data else " (a command that discards data needs --discard-data)"))
            bad += 1
            continue
        rc, out = sh(shlex.split(cmd), root)
        print(f"{cmd}: rc={rc} {out[-200:]}")
        bad += rc != 0
    for path in a.remove_worktree or []:
        if not in_tmp(path) or os.path.realpath(path) in {os.path.realpath(w) for w in [str(root), os.getcwd()]}:
            print(f"skip {path}: not in a temp folder, or the worktree this run is in")
            bad += 1
            continue
        rc, out = sh(["git", "worktree", "remove", path], root)
        print(f"worktree remove {path}: rc={rc} {out}")
        bad += rc != 0
    if a.remove_worktree:
        print(sh(["git", "worktree", "prune"], root)[1] or "pruned")
    if a.delete_merged:
        sh(["git", "fetch", "--prune"], root)
        ok, held = branches(root)
        for b in ok:
            rc, out = sh(["git", "branch", "-d", b], root)
            print(f"branch -d {b}: rc={rc} {out}")
            bad += rc != 0
        print("kept, not merged:", ", ".join(held) or "none")
    for path in a.remove_tmp or []:
        p = Path(path).resolve()
        if str(p.parent) not in tmp_roots() or not p.name.startswith("xtack-") or Path(path).is_symlink():
            print(f"skip {path}: not an xtack-* folder directly in a temp folder")
            bad += 1
            continue
        import shutil
        shutil.rmtree(p) if p.is_dir() else p.unlink()
        print(f"removed {p}")
    return 1 if bad else 0


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["discover", "report", "apply"])
    ap.add_argument("--root")
    ap.add_argument("--kill", type=int, action="append")
    ap.add_argument("--started", help="file with the PIDs this run started, one per line")
    ap.add_argument("--discard-data", action="store_true")
    ap.add_argument("--tmp-root", action="append", default=[])
    ap.add_argument("--stop-compose", action="append")
    ap.add_argument("--stop-cmd", action="append")
    ap.add_argument("--remove-worktree", action="append")
    ap.add_argument("--delete-merged", action="store_true")
    ap.add_argument("--remove-tmp", action="append")
    a = ap.parse_args()
    EXTRA_ROOTS.extend(a.tmp_root)
    root = root_of(a.root)
    if a.cmd == "discover":
        d = discover(root)
        print({k: sorted(v) if isinstance(v, set) else v for k, v in d.items()})
    elif a.cmd == "report":
        report(root)
    else:
        sys.exit(apply(root, a))


if __name__ == "__main__":
    main()
