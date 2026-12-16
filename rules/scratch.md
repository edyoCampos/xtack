# Scratch files

- Temporary files of a run go in one scratch directory outside the repository: rough notes, intermediate artifacts, helper scripts, repro output, copies of service data. Never in the repo root or any tracked folder, and never as an untracked file beside the code.
- Make the directory once, at the first need: `mktemp -d "${TMPDIR:-/tmp}/xtack-<skill>-XXXXXX"`. Write its path in the task list or the checkpoint and reuse it. Do not name it with `$$`: each Bash call is a new shell with a new PID.
- When the session names a scratchpad directory of its own (the Claude Code session scratchpad), make the directory inside it instead: `mktemp -d "<scratchpad>/xtack-<skill>-XXXXXX"`.
- Record the PID of every process you start in `<scratch>/pids`, one per line, so the cleanup can tell yours from the operator's.
- Creating files there needs no go, and it is not an outside-the-branch change (stop 3 of **xtack**).
- Two homes, split by durability. Anything a resume would need again goes to `.xtack/artifacts/<task-id>/` at the repository root: the plan, the findings of interrogate and blast-radius, the test matrix, the pause note. `.xtack/` is excluded from git by `state.py` and outlives /clear, a reboot, and a new session. Everything else is disposable and goes to the scratch directory: repro output, worktrees, service copies, coverage dumps, helper scripts. Never put a worktree, a service copy, or a large dump in `.xtack/`: tools that scan the repository would read it.
- Disposable means disposable. The system can clear it at a reboot or a cleanup routine, and the session scratchpad is not removed when the session ends. Nothing a resume needs lives there. Evidence the operator must keep goes to a folder the project names.
- Remove only the directories this run made, by their exact path, when the run ends. The **cleanup** skill lists what a long run leaves behind.
- A scratch directory that must run code from a worktree or a service copy keeps those inside it too, so one removal clears them.

Why: `/tmp` alone made every run pick its own path, and a run could drop files in the project root. A scratchpad grows without limit when nobody removes it (anthropics/claude-code issue 104612) and is deleted by routine temp cleanup even while a session still uses it (issue 78475).
