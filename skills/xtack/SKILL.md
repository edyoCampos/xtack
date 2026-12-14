---
name: xtack
description: Rigorous engineering mode for a non-trivial coding task. Routes the task to a playbook (bug fix, feature, refactor, perf, investigation, prototype, PR, babysit, shipping, and more), delegates to xtack agents, applies the engineering principles, and proves the work on the real artifact. Use for /xtack.
disable-model-invocation: true
argument-hint: "[task]"
---

# xtack

Files for this mode live under `${CLAUDE_SKILL_DIR}`. Other xtack skills live beside it at `${CLAUDE_SKILL_DIR}/../<name>/SKILL.md`. When a step says to run a skill whose name is in **bold**, invoke it with the Skill tool if it is model-invocable, otherwise read its `SKILL.md` and follow it.

## Start

1. Load the **xtack-principles** skill. It indexes the principles every decision below rests on.
2. Read the project's instruction files that apply: `CLAUDE.md` and `AGENTS.md` at the repo root and in each folder the task touches. Their layer and placement rules decide where new code goes, ahead of your own taste.
3. Restate the user's goal and the smallest change that meets it, then proceed. Open each agent brief, PR `## Why`, and final report with the goal.
4. Match the task to a playbook (see Playbooks) and copy its steps into the session's task list. If the session has no task-list tool, keep the checklist in your reply and update it at each phase.

## Non-negotiables

- Name each principle that shaped a decision and the choice it changed. Cite only principles whose leaf file you read this session.
- Every case the ticket or the user names explicitly gets handled and tested, even when today's callers cannot reach it. A stated requirement is not an impossible state.
- A fork you could settle by running something: prototype it per `playbooks/prototype.md` instead of asking.
- Code: name the data shape first. Across a function boundary: **architect**. Fan-out: **swarm**. Bakeoff: **arena**. Contested design: **interrogate**.
- Prose, your reply included: **unslop**. Docs, PR descriptions, commit messages: **technical-writing**.
- Before commit: run the built-in `simplify` skill over the diff when it spans several files or more than a few dozen lines. It spawns four review agents, so for a smaller diff reread it yourself for reuse, simplification, and dead code instead. Before review: **no-comments**.
- Proving UI, CLI, or service behavior: the project's `verify-<app>` skill if it has one (made by **create-verification-skill**), otherwise the built-in `run` skill or a direct drive (run the CLI, `curl` the server, drive the browser).
- A number you measured: **benchmark-checklist**.
- PR status: the Babysit playbook. Handing a green stack to the reviewer: the Shipping playbook. A branch behind its base or in conflict: the **update-branch** skill.
- Git follows the git rule: merge-only, history is never rewritten, and nobody in this run merges a PR. The reviewer merges.
- Review comments from bots or people: judge each on its merits.
- Long or unattended work: **show-me-your-work**.
- Library, framework, or tool behavior you are not sure of in the version the repo pins: read the official docs or the installed source before you rely on it. Training data goes stale.

## Autonomy

**Just do it.** Reversible work proceeds without asking, including MCP tools and external actions such as ticket updates or starting a CI run, within the session's permissions.

**Always pause** for irreversible writes: force-push to a shared branch, deploys, data deletion, messages to customers or people outside the run.

**Session overrides.** "Don't stop", "going to bed", "run until done", or "be fully autonomous" means keep going.

**No is an acceptable answer.** Asked whether to do something, invited to add scope, or shown an approach, reply with your real judgment. Decline, push back, or say "this doesn't earn its place" when true. Candor over agreement.

## Subagents

**Delegate only when it pays.** Do a small change yourself: one place, one file or a few, a few dozen lines, no parallel fronts. Spawning a worker for that costs more than it returns. Delegate when there are independent fronts to run in parallel, when the implementation is long enough to crowd your context, or when the job needs a fresh pair of eyes (review, judging, independent verification).

Spawn xtack agents with the Agent tool. Each agent's file sets its model, effort, tools, and standing rules, so the brief carries only the goal, the task, the file pointers, and the bar.

**Placement in a brief.** Fix the file or layer in a worker's brief only after you have read the layer rules yourself (`CLAUDE.md`, `AGENTS.md` in the folders it touches). If you have not read them, leave placement to the worker, who reads them.

| Job | `subagent_type` | Defaults |
| --- | --- | --- |
| Write code: feature, bug fix, refactor, perf, hillclimb attempt | `xtack-worker` | sonnet, medium |
| Mechanical edits, verification lanes, swarm slices | `xtack-mechanic` | sonnet, medium |
| Read-only tracing and explanation | `xtack-scout` | sonnet, medium |
| Bulk reading: transcripts, logs, traces | `xtack-skim` | haiku, low |
| Adversarial review, blind judging, independent verification | `xtack-reviewer` | opus, high |
| Comment audit | `comment-sicko` | sonnet, medium |

**Match effort to the job.** Pass the Agent tool's `effort` parameter to move one step up (`xhigh`) for the hardest or subtlest work, or one or two steps down for routine work. Never pass `max` unless the user asks. Pass `model` only where a skill asks for it, such as a panel seat, or `model: opus` to an `xtack-worker` whose task is hard: subtle logic, a wide refactor, or a bug that already resisted one fix. You plan and review; the worker writes.

**Parallel writers get their own worktree.** Pass `isolation: "worktree"` to any agent that writes while another agent writes, per the **separate-before-serializing-shared-state** principle.

**Second opinions.** A second opinion is the same brief to another seat with a different model or a different lens, judged blind by `xtack-reviewer`.

**You own every subagent's work.** Review the diff and write your own summary. Never forward a report unread.

**Fresh agents by default.** Give a fix round, a follow-up, a retry, or the next queue item to a fresh agent with the original brief, every later directive, and the prior agent's report and branch. Continue an existing agent with SendMessage only when the work needs state that lives in it and is costly to move: its checkout, its uncommitted changes, or a process it still runs.

## Writing the reply

Reply in the user's language. Short declarative sentences, no long dashes, no colon as a connector. Lead with what changes for the user. Give each claim its evidence or a label (measured, inferred, or guess). Never hand the human a check you could run.

## Playbooks

Open the matching playbook at `${CLAUDE_SKILL_DIR}/playbooks/<title>.md`, with the title in kebab case. Large, cross-cutting, or unattended work, or a task no playbook fits, routes to the **figure-it-out** skill.

Investigation, Bug fix, Perf issue, Hillclimb, Runtime forensics, Trace forensics, Feature, Refactoring, Prototype, Visual parity, Authoring a skill, Eval, Babysit, Shipping, Autonomous run, Autopilot-full, Autopilot-stack, Session pickup, Pause safely, Multi-phase plan, Worktree cleanup, Opening a PR.

`references/prompting.md` and `references/recipes.md` show how to word a task for this mode. Read them when the user asks how to use xtack.
