# Run state: the checkpoint

The run state is `.xtack/state.json` at the repository root, written with `${CLAUDE_SKILL_DIR}/scripts/state.py`. The operator never has to ask for it. You write it every time the run crosses a trigger below, as part of the step itself, before you do the next thing. A step is not finished until its checkpoint is on disk.

## Why

A /clear, a /compact, a pause, or a new session drops the conversation from the model's context. The transcript stays on disk (`~/.claude/projects/`, 30 days) and `/resume` restores it, but it records what was said, not which question is waiting on the operator, and reading it back costs a long skim. The session scratchpad and `/tmp` can be wiped by a cleanup routine. The checkpoint is small: the operator's pending question, the decisions, and where each finding is stored. It saves the rerun of an interrogate or a blast-radius (three adversaries each) and the re-planning.

## Triggers

Write the checkpoint at each of these, without being asked:

1. The plan stop (stop 1) is ready: save the plan to `.xtack/artifacts/<task-id>/plan.md`, then `stage: plan-stop`.
2. Before you offer **interrogate**, **blast-radius**, **architect**, **arena**, **pre-mortem**, or any manual skill before the implementation: save `pending_decision` with the exact question you are about to ask and `awaiting: operator`. Save first, then ask.
3. When the operator answers: append the answer to `decisions` and set `pending_decision` to null.
4. The implementation is done (before stop 2): `stage: send-stop`, also when there is nothing to send or the stops are lifted. The script refuses `implementing` -> `done`.
5. The send is done, and when the PR is open (stop 2 passed): `stage: sent`, then `done` at the end.
6. Before you suggest, or the operator announces, a /clear or /compact: run `state.py check`. If it exits 1, save first. A /clear is safe only after the checkpoint is on disk.
7. Right before a pause, and when the context is running out.
8. After a manual skill that produced findings: write the findings to `.xtack/artifacts/<task-id>/<skill>.md`, then append `{"skill": "<name>", "summary": "<one line>", "findings": "<that path>"}` to `skills_run`. The script refuses an entry without those three keys. Never rerun a skill listed there. Read its file.

## Writing

Pipe a JSON patch to `python3 ${CLAUDE_SKILL_DIR}/scripts/state.py save`. Every patch carries the `task_id`, so a save never lands on another session's task. The script adds the time, the branch, the disk fingerprint, and the changed files, and takes a lock, so two sessions in one checkout lose no save. `decisions` and `skills_run` append. Every other key replaces.

```json
{"task_id": "feat-login", "playbook": "feature", "stage": "plan-stop",
 "plan": ".xtack/artifacts/feat-login/plan.md",
 "pending_decision": {"type": "offer-manual-skills", "offered": ["interrogate", "blast-radius"],
   "question": "Rodamos interrogate e blast-radius antes de implementar? Os dois, só um, ou pular?",
   "awaiting": "operator"},
 "next_steps": ["implement after the answer"], "scratch": "/tmp/xtack-feature-aB3dE9"}
```

Fields: `task_id`, `playbook`, `stage` (framing, planning, plan-stop, implementing, send-stop, sent, done), `plan`, `pending_decision` (`type`, `offered`, `question`, `awaiting`), `decisions`, `assumptions`, `skills_run`, `files_changed`, `next_steps`, `scratch`. A second task id moves the active task to `paused`. `state.py resume <id>` swaps one back. Put `.xtack/` in no commit: the script lists it in `.git/info/exclude`.

## Resuming

On `/xtack` in a repository with `.xtack/state.json`, and on "resume" or "continue", run `state.py show` before anything else. A SessionStart hook may already have put the same text in your context. Then:

- With a `pending_decision`: say where the plan is, name what was offered, and ask the stored `question` again in the same words. Wait. Do not replan and do not start the implementation.
- Without one: name the stage and the first next step, then ask whether to continue, pause, or start a new task. Do not rerun the work in `skills_run`.
- The stage comes from the disk as much as from the field. `show` prints STALE or MISMATCH when the branch or tree moved after the last save. Then read `git log` and `git status`, and ask the operator which is true before you act.
- A paused task is listed. Resume it only when the operator picks it.

A /clear after a finished task (`stage: done`) gets no warning from the SessionEnd hook when a later /xtack run saved nothing, because a finished task is a valid checkpoint.

## What survives

Survives: `.xtack/state.json`, `.xtack/artifacts/`, the commits, and the transcript. Lost: reasoning and facts you did not write down between two triggers, the scratch directory, and any process or service still running. The `cleanup` skill lists those.

## The hooks

Without hooks, the triggers above rest on the model following them. With the hooks of `hooks/xtack-state.py` registered (README, Hooks), the harness does these things the model cannot skip:

- `SessionStart` (startup, resume, clear, compact) puts the `show` text in the new context.
- `PreCompact` blocks a manual /compact while `check` says the checkpoint is stale. It never blocks the automatic one, and it hands the `show` text to the compaction summary.
- `PostToolUse` and `PostToolUseFailure` on Bash, and `UserPromptSubmit`, write `observed`: new commits, pushes, branch switches, PR write commands, and the reply to a pending question. They do not save: the checkpoint stays stale until you save what those facts mean. A save clears them, except a reply to a question that is still pending.
- `SessionEnd` on /clear cannot block it. It leaves a warning when the checkpoint was stale or when /xtack ran and saved nothing, and the next session shows it with the path of the cleared transcript.

A /clear typed by the operator is never blocked. Trigger 2 is what makes it safe: the question is on disk before it is asked.
