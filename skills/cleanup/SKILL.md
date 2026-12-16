---
name: cleanup
description: "Clean the local leftovers of a long run, for any stack: stack processes, disposable local services, worktrees in a temp folder, merged local branches, scratch folders. Discovers what the project uses first, lists, and removes only what you name. Use at the end of a long /xtack run, an interrogate or blast-radius session, or when the operator says clean up."
disable-model-invocation: true
---

# Cleanup

Long runs leave processes, containers, worktrees, branches, and scratch folders. The leftovers fill the disk and make later runs read stale state. This skill finds what the project uses, lists what is left, and removes only what you name. It is not for the worktrees of other chats: for those, use the Worktree cleanup playbook of **xtack**.

`${CLAUDE_SKILL_DIR}/scripts/cleanup.py` does the work. No stack is written in the script: markers, process names, and stop commands live in `${CLAUDE_SKILL_DIR}/references/stacks.tsv`. Add a row there for a tool the table misses, with the stop command from that tool's docs.

## Steps

0. **Discover.** Run `cleanup.py discover`, and read the project's `AGENTS.md`, `CLAUDE.md`, `Makefile`, and `package.json` or `pyproject.toml` scripts for anything the script cannot see: how local services start, the long-running processes, and a folder of notes or evidence to keep. Write down the runtime, the local services and how each starts, and the processes. If the stack is not recognized, list what you see and ask before you go on.
1. **Report.** Run `cleanup.py report`. It lists, and changes nothing.
2. **Processes.** Kill by PID, only the PIDs this run started. The run records each PID it starts in `<scratch>/pids`, one per line (`rules/scratch.md`). `cleanup.py apply --kill <pid> --started <scratch>/pids` refuses a PID that is not in that file. A process you did not record is listed and asked about. Never `pkill` or kill by name.
3. **Local services.** Only services this run brought up, never the project's main one. A compose file: `apply --stop-compose <file>` removes the containers and keeps the volumes, then checks `docker ps -a` and `docker volume ls` for the project's label. A dedicated CLI: `apply --stop-cmd '<command from the table>'`, which keeps its data. Data goes only with `--discard-data`, for a service this run created and that holds nothing the operator wants, and the operator names it. A linked worktree never stops the main checkout's services. A native service process: kill its PID like step 2. Stop the service, and do not reset a database or run a migration down. Stop 3 of **xtack** applies: a service you did not start needs the operator's go by name.
4. **Worktrees.** `apply --remove-worktree <path>` for the ones in a temp folder. It runs `git worktree remove` without force, so a dirty worktree is refused. Show a refused one to the operator.
5. **Branches.** `apply --delete-merged` runs `git fetch --prune` and `git branch -d` on the local branches merged into the base. It lists the unmerged ones. Never `-D`. Show the list before the apply, per the git rule.
6. **Scratch.** `apply --remove-tmp <path>` for the `xtack-*` folders this run made (`rules/scratch.md`). Keep the folders of notes or evidence the project names, and everything in `.xtack/`. A scratch folder inside a session scratchpad needs `--tmp-root <scratchpad>` on the report and the apply.
7. **Repository.** `git status --short --ignored` is in the report. Ignored build output is normal. A support file in the tree moves to the scratch folder, and you say what it was. Switching to the base branch and pulling is the operator's call: ask.

When a step is in doubt, list and ask. Never force.

**Reply:** the stack detected in step 0, what was stopped, removed, and deleted, what was left and why, and the output of the final report.
