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
import json
import os
import subprocess
import sys
from pathlib import Path

STATE = Path(__file__).resolve().parent.parent / "skills" / "xtack" / "scripts" / "state.py"


def run(root: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, "-I", str(STATE), *args, "--root", root], capture_output=True, text=True, timeout=10)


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
        seen = {"prompt": ev.get("prompt", "")} if name == "UserPromptSubmit" else {"command": (ev.get("tool_input") or {}).get("command", "")}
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
