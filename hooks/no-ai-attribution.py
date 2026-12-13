"""PreToolUse hook: block AI attribution in commits, PRs, releases, code, and files.

Reads the hook input on stdin (https://code.claude.com/docs/en/hooks). Exit 2 blocks
the tool call and shows stderr to Claude as the reason. Checks the Bash command, any
message file it passes (-F, --file, --body-file, --notes-file), and the text that
Write, Edit, MultiEdit, and NotebookEdit would put in a file.

The patterns name AI tools, not AI in general, so product text about an AI feature
still passes.
"""
import json
import re
import shlex
import sys
from pathlib import Path

TOOLS = r"(claude|anthropic|openai|chatgpt|gpt-?\d|copilot|cursor|gemini|codex|devin)"
PATTERNS = [
    rf"co-?authored-?by:[^\n]*{TOOLS}",
    r"noreply@anthropic\.com",
    r"claude\.com/claude-code",
    r"\U0001F916\s*generated",
    rf"(generated|written|created|authored|made|assisted|co-?written)\s+(with|by|using)\s+\[?{TOOLS}",
    rf"(gerad|escrit|feit|criad)[oa]s?\s+(com|pel[oa]|por|usando)\s+(o\s+|a\s+)?\[?{TOOLS}",
]
FOUND = re.compile("|".join(f"(?:{p})" for p in PATTERNS), re.IGNORECASE)
FILE_FLAGS = {"-F", "--file", "--body-file", "--notes-file"}


def texts(tool: str, args: dict, cwd: str) -> list[str]:
    if tool == "Bash":
        command = args.get("command", "")
        out = [command]
        try:
            words = shlex.split(command)
        except ValueError:
            words = command.split()
        for flag, value in zip(words, words[1:]):
            if flag in FILE_FLAGS and value != "-":
                path = Path(cwd, value).expanduser()
                if path.is_file() and path.stat().st_size < 1_000_000:
                    out.append(path.read_text(errors="replace"))
        return out
    if tool == "MultiEdit":
        return [e.get("new_string", "") for e in args.get("edits", [])]
    return [str(args.get(k, "")) for k in ("content", "new_string", "new_source")]


def main() -> int:
    event = json.load(sys.stdin)
    for text in texts(event.get("tool_name", ""), event.get("tool_input") or {}, event.get("cwd", ".")):
        hit = FOUND.search(text)
        if hit:
            print(
                f"Blocked: AI attribution ({hit.group(0)!r}). The user forbids crediting an AI tool "
                "in commits, PRs, releases, code, or files. Remove it and retry.",
                file=sys.stderr,
            )
            return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
