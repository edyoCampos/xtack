"""Hook for the /xtack run state: SessionStart, SessionEnd, PreCompact, and the three recorders.

Registered by the user in settings.json (README, Hooks). Outside a repository with
`.xtack/state.json` it does nothing, except one warning after /clear.
  SessionStart (startup|resume|clear|compact): print the resume text as context.
  SessionEnd:   on /clear, note in `.xtack/warn` when the last checkpoint is stale or a
                /xtack run left none. The hook cannot block /clear
                (https://code.claude.com/docs/en/hooks).
  PreCompact:   a manual /compact is blocked while the checkpoint is stale. An automatic
                one is never blocked. The resume text goes to the compaction summary.
  PostToolUse, PostToolUseFailure (Bash), UserPromptSubmit: record commits, pushes, branch
                switches, PR write commands, and the reply to a pending question in `observed`.
"""
import importlib.util
import json
import os
import re
import subprocess
import sys
from pathlib import Path

PR_VERBS = {"create", "edit", "ready", "comment", "review", "close", "reopen"}
KEYWORDS = {"if", "then", "elif", "else", "while", "until", "do", "!", "{"}
STATE = Path(__file__).resolve().parent.parent / "skills" / "xtack" / "scripts" / "state.py"


def run(root: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, "-I", str(STATE), *args, "--root", root], capture_output=True, text=True, timeout=10)


def command_parser():
    """The simple-command splitter of the git guard, so both hooks read a command the same way."""
    spec = importlib.util.spec_from_file_location("guard", Path(__file__).with_name("no-history-rewrite.py"))
    guard = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(guard)
    return guard.simple_commands


def writes_pr(words: list[str]) -> bool:
    """True when this simple command is a `gh` call that writes to a pull request."""
    while words and words[0] in KEYWORDS:
        words = words[1:]
    if words[:1] == ["timeout"]:
        words = words[1:]
        while words and (words[0].startswith("-") or words[0][:1].isdigit()):
            words = words[1:]
    if not words or words[0].rsplit("/", 1)[-1] != "gh":
        return False
    args = words[1:]
    while args[:1] and args[0].startswith("-"):
        args = args[2 if args[0] in ("-R", "--repo") else 1:]
    if args[:1] == ["pr"]:
        return next((a for a in args[1:] if not a.startswith("-")), "") in PR_VERBS
    if args[:1] != ["api"]:
        return False
    method, endpoint, fields, rest = "", "", False, iter(args[1:])
    for a in rest:
        if a in ("-X", "--method"):
            method = next(rest, "")
        elif a.startswith(("-X", "--method=")):
            method = a.split("=", 1)[1] if "=" in a else a[2:]
        elif a.startswith(("-f", "-F", "--field", "--raw-field", "--input")):
            fields = True
            if a in ("-f", "-F", "--field", "--raw-field", "--input"):
                next(rest, "")
        elif a in ("-H", "--header", "-q", "--jq", "-t", "--template", "-p", "--preview", "--hostname", "--cache"):
            next(rest, "")
        elif not a.startswith("-"):
            endpoint = endpoint or a
    # gh api sends POST when it has fields and no explicit method.
    method = method or ("POST" if fields else "GET")
    return method.upper() in ("PATCH", "POST", "PUT") and re.search(r"(^|/)pulls(/|\?|$)", endpoint) is not None


def pr_command(command: str) -> str:
    return command if any(writes_pr(w) for w in command_parser()(command)) else ""


def used_xtack(transcript: str) -> bool:
    try:
        return "<command-name>/xtack</command-name>" in Path(transcript).read_text(errors="ignore")
    except OSError:
        return False


def main() -> None:
    ev = json.load(sys.stdin)
    cwd = ev.get("cwd") or os.getcwd()
    name = ev.get("hook_event_name")
    top = subprocess.run(["git", "-C", cwd, "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or cwd
    state_file = Path(top) / ".xtack" / "state.json"
    warn = Path(top) / ".xtack" / "warn"

    if name == "SessionEnd" and ev.get("reason") == "clear":
        msg = ""
        if state_file.exists():
            r = run(top, "check")
            msg = r.returncode != 0 and "the last checkpoint was stale or unreadable at /clear: " + (r.stdout.strip() or "state.py failed")
        elif used_xtack(ev.get("transcript_path", "")):
            msg = "/xtack ran in the cleared session and no checkpoint exists"
        if msg:
            subprocess.run([sys.executable, "-I", str(STATE), "warn", "--root", top], input=msg + f". The cleared session is at {ev.get('transcript_path', 'unknown')} (resume it with /resume).", text=True, timeout=10)
    elif name in ("PostToolUse", "PostToolUseFailure", "UserPromptSubmit") and state_file.exists():
        # Silent: stdout of UserPromptSubmit would be added to the context.
        seen = {"prompt": ev.get("prompt", "")} if name == "UserPromptSubmit" else {"pr_command": pr_command((ev.get("tool_input") or {}).get("command", ""))}
        subprocess.run([sys.executable, "-I", str(STATE), "observe", "--root", top], input=json.dumps(seen), capture_output=True, text=True, timeout=10)
    elif name == "SessionStart":
        parts = []
        if warn.exists():
            parts.append("WARNING: " + warn.read_text().strip())
            warn.unlink()
        if state_file.exists():
            parts.append(run(top, "show").stdout.strip())
        text = "\n".join(p for p in parts if p)
        if text:
            print(json.dumps({"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": text}}))
    elif name == "PreCompact" and state_file.exists():
        stale = run(top, "check")
        if ev.get("trigger") == "manual" and stale.returncode in (1, 2):
            print("Checkpoint problem: " + (stale.stdout.strip() or stale.stderr.strip()[-200:]) + ". Save it with state.py save, then run /compact again.", file=sys.stderr)
            sys.exit(2)
        print(run(top, "show").stdout.strip())


if __name__ == "__main__":
    main()
