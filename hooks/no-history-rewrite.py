"""PreToolUse hook for Bash: block git commands that rewrite history or merge a PR.

The user's git rules (rules/git.md): merge-only, never rewrite history, never merge
a pull request. Exit 2 blocks the call and shows stderr to Claude as the reason
(https://code.claude.com/docs/en/hooks). The command is split into simple commands
and each git or gh call is judged by its real subcommand and flags, so text that
only mentions a forbidden word (a commit message, a grep pattern) passes.
"""
import json
import os
import re
import shlex
import sys

GIT_OPTS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"}
WRAPPERS = {"sudo", "command", "exec", "nice", "nohup", "time", "env"}


def strip_heredocs(command: str) -> str:
    """Drop heredoc bodies: they are data (a commit message, a file), not commands."""
    out, ends = [], []
    for line in command.split("\n"):
        if ends:
            if line.strip() == ends[0]:
                ends.pop(0)
            continue
        out.append(line)
        ends += [m.group(2) for m in re.finditer(r"<<-?\s*(['\"]?)(\w+)\1", line)]
    return "\n".join(out)


def strip_comments(command: str) -> str:
    """Drop `#` comments outside quotes and keep the newline, which separates the next command."""
    out, quote, i = [], "", 0
    while i < len(command):
        c = command[i]
        if c == "\\" and quote != "'":
            out.append(command[i:i + 2])
            i += 2
            continue
        if quote:
            quote = "" if c == quote else quote
        elif c in "'\"":
            quote = c
        elif c == "#" and (i == 0 or command[i - 1] in " \t\n;&|()"):
            end = command.find("\n", i)
            i = len(command) if end < 0 else end
            continue
        out.append(c)
        i += 1
    return "".join(out)


def simple_commands(command: str) -> list[list[str]]:
    """Split on shell operators outside quotes, so quoted text stays one word."""
    lex = shlex.shlex(strip_comments(strip_heredocs(command)), posix=True, punctuation_chars=";&|()<>\n")
    lex.whitespace = " \t\r"
    lex.whitespace_split = True
    lex.commenters = ""
    try:
        tokens = list(lex)
    except ValueError:
        tokens = command.split()
    out, words = [], []
    for token in tokens + [";"]:
        if set(token) <= set(";&|()<>\n"):
            while words and (words[0] in WRAPPERS or re.fullmatch(r"\w+=.*", words[0])):
                words = words[1:]
            if words:
                out.append(words)
            words = []
        else:
            words.append(token)
    return out


def short_flags(args: list[str]) -> str:
    return "".join(a[1:] for a in args if a.startswith("-") and not a.startswith("--"))


def git_reason(args: list[str]) -> str | None:
    i = 0
    while i < len(args) and args[i].startswith("-"):
        i += 2 if args[i] in GIT_OPTS_WITH_VALUE else 1
    if i >= len(args):
        return None
    sub, rest = args[i], args[i + 1:]
    if sub == "rebase" and not {"--abort", "--quit"} & set(rest):
        return "git rebase"
    if sub == "reset" and "--hard" in rest:
        return "git reset --hard"
    if sub == "commit" and "--amend" in rest:
        return "git commit --amend"
    if sub in {"filter-branch", "filter-repo"}:
        return f"git {sub}"
    if sub == "push":
        if any(a == "--force" or a.startswith("--force-with-lease") or a == "--force-if-includes" for a in rest):
            return "force push"
        if "f" in short_flags(rest) or any(a.startswith("+") for a in rest if not a.startswith("-")):
            return "force push"
    if sub == "branch":
        flags = short_flags(rest)
        if "D" in flags or (("d" in flags or "--delete" in rest) and ("f" in flags or "--force" in rest)):
            return "git branch -D"
    return None


def gh_reason(args: list[str]) -> str | None:
    if args[:2] == ["pr", "merge"]:
        return "gh pr merge"
    if args[:1] == ["api"] and any(re.search(r"pulls/\d+/merge\b", a) for a in args):
        return "merge API"
    return None


def main() -> int:
    event = json.load(sys.stdin)
    if event.get("tool_name") != "Bash":
        return 0
    for words in simple_commands((event.get("tool_input") or {}).get("command", "")):
        name = words[0].rsplit("/", 1)[-1]
        reason = git_reason(words[1:]) if name == "git" else gh_reason(words[1:]) if name == "gh" else None
        if reason:
            config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
            print(
                f"Blocked: {reason}. The user's git rules are merge-only: never rewrite history "
                "(rebase, reset --hard, amend, force-push, branch -D) and never merge a PR; the reviewer "
                "merges. Update a branch with `git merge --no-ff origin/<base>` and a plain push "
                f"(read {config}/skills/update-branch/SKILL.md; the skill is manual). Back out of a merge with `git merge --abort`.",
                file=sys.stderr,
            )
            return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
