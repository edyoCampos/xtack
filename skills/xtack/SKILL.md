---
name: xtack
description: Rigorous engineering mode for a non-trivial coding task. Routes the task to a playbook (bug fix, feature, refactor, perf, investigation, prototype, PR, babysit, shipping, and more), delegates to xtack agents, applies the engineering principles, and proves the work on the real artifact. Use for /xtack.
disable-model-invocation: true
argument-hint: "[task]"
---

# xtack

Files for this mode live under `${CLAUDE_SKILL_DIR}`. Other xtack skills live beside it at `${CLAUDE_SKILL_DIR}/../<name>/SKILL.md`. When a step or playbook names a skill to run, in **bold** or in backticks, invoke it with the Skill tool if it is model-invocable, otherwise read its `SKILL.md` and follow it. In a `SKILL.md` you read this way, the CLAUDE_SKILL_DIR variable is not substituted: it means that skill's own folder.

## Start

1. Load the **xtack-principles** skill. It indexes the principles every decision below rests on.
2. Read the project's instruction files that apply: `CLAUDE.md` and `AGENTS.md` at the repo root and in each folder the task touches. Their layer and placement rules decide where new code goes, ahead of your own taste.
3. Run `python3 ${CLAUDE_SKILL_DIR}/scripts/state.py show` before anything else, whatever the ask says. This step is the guarantee that the state is read: a `SessionStart` hook may print the same text, but the hooks are optional. If it prints an active task, tell the operator its `task_id`, `stage`, and `next_steps` before any other action, and ask whether to continue that task, pause it (`state.py pause`), or start a new one. If it prints a `PENDING DECISION`, ask that exact question first. A task in `stage: sent` with no pending decision still counts as active. Then read `${CLAUDE_SKILL_DIR}/references/checkpoint.md`: its Resuming section when a state exists or the operator says resume or continue, its Triggers otherwise, because from here on you write the run state at each trigger without being asked. Temporary files follow the scratch rule (`rules/scratch.md`): disposable ones in the run's scratch directory, never in the repository, and what a resume needs in `.xtack/artifacts/<task-id>/`.
4. Restate the user's goal and the smallest change that meets it. Open each agent brief, the PR's opening paragraph, and the final report with the goal.
   If the ask leaves a rule, a limit, or an edge case open, read `${CLAUDE_SKILL_DIR}/../ambiguity-gate/SKILL.md` and follow it before the diagnosis. Do this also when the stops are lifted or no one will answer: the gate then reports the gap as open and never builds on a guess. Its questions may be asked before stop 1. With no stop 1, its table goes in the reply.
5. Match the task to a playbook (see Playbooks) and copy its steps into the session's task list. If the session has no task-list tool, keep the checklist in your reply and update it at each phase.

## Non-negotiables

- Name each principle that shaped a decision and the choice it changed. Cite only principles whose leaf file you read this session.
- Every case the ticket or the user names explicitly gets handled and tested, even when today's callers cannot reach it. A stated requirement is not an impossible state.
- A fork you could settle by running something: prototype it per `playbooks/prototype.md` instead of asking.
- Code: name the data shape first. Across a function boundary: **architect**. Fan-out: **swarm**. Bakeoff: **arena**. Contested design: **interrogate**.
- Prose, your reply included: **unslop**. Docs, PR descriptions, commit messages: **technical-writing**.
- Before commit: run the built-in `simplify` skill over the diff when it spans several files or more than a few dozen lines. It spawns four review agents, so for a smaller diff reread it yourself for reuse, simplification, and dead code instead..
- Comments and doc comments follow the project: its `CLAUDE.md` or `AGENTS.md`, its lint config (such as `eslint-plugin-jsdoc` or `pydocstyle`), and the files around the change. Where the project sets nothing, write the language's standard doc comment per its official guide (TSDoc or JSDoc in TypeScript and JavaScript, PEP 257 docstrings in Python, `///` in Rust, Go doc comments, Javadoc in Java), on public or exported API only. Say what the signature does not: the contract, units, errors, and side effects. Never restate a parameter's name.
- Before the send checkpoint, reread the comments this run wrote. Delete the ones that repeat the code and keep the ones that say why. Change a comment the base already had only when this change made it wrong. The **no-comments** audit deletes far more and stays manual: offer it at the send checkpoint.
- Proving UI, CLI, or service behavior: the project's `verify-<app>` skill if it has one (made by **create-verification-skill**), otherwise the built-in `run` skill or a direct drive (run the CLI, `curl` the server, drive the browser).
- A number you measured: **benchmark-checklist**.
- PR status: the Babysit playbook. Handing a green stack to the reviewer: the Shipping playbook. A branch behind its base or in conflict: the **update-branch** skill.
- Git follows the git rule: merge-only, history is never rewritten, and nobody in this run merges a PR. The reviewer merges.
- Review comments from bots or people: judge each on its merits.
- Long or unattended work: **show-me-your-work**.
- Library, framework, or tool behavior you are not sure of in the version the repo pins: read the official docs or the installed source before you rely on it. Training data goes stale.

## Checkpoints

Three stops where the operator steers. At each one, show what you are about to do and wait for the reply. The reply can be a go, a correction, or a manual skill that refines a decision first.

**1. Plan, before the first edit.** Stop after the playbook's reading and diagnosis (the root cause in Bug fix, the design in Feature or Refactoring, the measured cause in Perf issue) and before the first change to a tracked file. Show:

- the goal and the smallest change that meets it;
- the playbook and the steps left;
- each decision taken, with the alternative you rejected;
- what stays unproven, with the **ambiguity-gate** table when it ran;
- every action that would change state outside the branch (see stop 3);
- when the run will write or change tests, the case matrix from **test-matrix**: each case, its category and layer, and the cases left out with the reason;
- the manual skills that would settle the decision you are least sure of, one line each on what it would settle. Offer only the ones that fit: **architect** for the shape, **interrogate** to attack the plan, **pre-mortem** for how the plan would fail, **arena** to compare implementations, **blast-radius** for effects outside the diff, **sharpen** or **in-your-own-words** when the ask itself is unclear. If you routed to **figure-it-out**, say so here and show its phase list as the plan.

Investigation, Runtime forensics, Trace forensics, Prototype, and Multi-phase plan skip this stop, because their reply is already the stop.

**2. Send, before anything leaves the machine.** Before the run's first push, PR, comment, review reply, ticket write, or repository creation, show exactly what goes out: the branch and its commits, the PR title and body, or the comment text. When the run built a test matrix, run its **test-matrix** sabotage and gate before that first push and show their output, also when this stop is lifted. PR text always comes from `playbooks/opening-a-pr.md`, which reads the project's own template first, even when the operator asks only to see it. After the go, later sends of the same kind in the same run proceed, and the reply lists them. A send of a new kind stops again.

**3. Outside the branch, before it changes.** Git restores the branch's files, and nothing else. Before any action that changes other state, get the operator's go for that action by name. Such state includes a database (reset, migration down, seed over existing rows), containers and volumes, files outside the repository, global config or global installs, other worktrees and branches, services the operator left running, and caches other projects share. List the actions you foresee at the plan stop. One that comes up later stops the run there. A backup does not replace the go. State this run created itself, such as its scratch directory or a container it started, is exempt. Prefer an isolated copy you create over shared state: then no stop is needed.

**Checkpoint and /clear.** Write the run state at each trigger of `references/checkpoint.md`, with the question saved before you ask it. Suggest a /clear or /compact only after `state.py check` passes.

**Lifting the stops.** A session override (see Autonomy) lifts stops 1 and 2. The Autonomous run, Autopilot-full, and Autopilot-stack playbooks run without them, because the operator started them to be away. Stop 3 lifts only for an action the operator named. Unattended, skip that action, use an isolated copy, or report it open.

## Autonomy

**Just do it, between the checkpoints.** Reversible local work proceeds without asking, including reading through MCP tools, within the session's permissions. Anything that leaves the machine waits for the send checkpoint.

**Always pause** for irreversible writes: force-push to a shared branch, deploys, data deletion, messages to customers or people outside the run, and any change to state outside the branch (stop 3).

**Session overrides.** "Don't stop", "going to bed", "run until done", "be fully autonomous", or the same in the operator's language, means keep going and skip stops 1 and 2.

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
