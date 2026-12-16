---
name: pre-mortem
description: "Assume an approved plan already shipped and failed, work backward to its likely causes, and turn each into an early signal plus a probe run now, a plan amendment, or a kill criterion. Use for /pre-mortem, 'pre-mortem this plan', or at the /xtack plan stop before the first edit."
disable-model-invocation: true
argument-hint: "[plan]"
---

# Pre-mortem

Run this before any code exists. Picture the plan as shipped and failed, find out why, and change the plan or arm a tripwire while that is still cheap. The method follows Gary Klein, "Performing a Project Premortem" (Harvard Business Review, 2007): https://hbr.org/2007/09/performing-a-project-premortem

How it differs from its neighbors: **interrogate** also takes a plan, but it keeps only findings a run proves and drops every risk that needs the future to matter. **blast-radius** finds what a concrete change breaks outside its diff. This skill keeps those future risks: each likely cause stays, unproven, as long as it names an early signal, and it leaves the plan with amendments and kill criteria for the execution.

## 1. Input

The plan is one of these: the /xtack plan at stop 1, an **architect** sketch, a plan file (such as one from the Multi-phase plan playbook), or a plan the user wrote. With no plan, say so and stop. Read the files the plan names.

## 2. Define failure

Write the failure as one concrete sentence, taken from the plan's definition of done: the predicate came out false, a case the user named broke after merge, the work cost more than a bound you state, or the change was reverted. If the plan has no definition of done, write one. That is the first amendment.

## 3. Two independent lists

The author of a plan defends it, so a second voice writes its causes without seeing the author's list.

- Write your own list first, to a file in the run's scratch directory (`rules/scratch.md`). It is the record that the lists were independent.
- Then spawn one `xtack-scout` with the plan, the failure sentence, and the brief below, in the foreground (the Agent tool's background option off), so its answer comes back before you go on. Do not end your turn to wait for it. Never pass it your list.
- Merge the lists. A cause on both lists is one entry, marked as found by both.

> This plan shipped and failed as described. Work backward and list the causes that most likely made it fail, at most eight. For each, name the element of the plan or the repository it hits (a step, a `file:line`, a dependency, an assumption), its category, and the first thing someone could observe that would show it early. Read the code the plan touches and cite `file:line`, numbering lines one file at a time. Leave out any cause that would fit any plan. The categories:
>
> - **Wrong premise.** A requirement, a data shape, or a library behavior the plan assumes and nobody checked.
> - **Unmapped dependency.** Code, an ordering, a service, data, a team, or a config that the plan affects without naming it.
> - **Underestimated cost.** Size, a missing test harness, slow CI, a review queue, a migration window.
> - **Weak verification.** The planned proof measures a proxy, or it cannot fail.
> - **Ambiguous scope.** A case the request leaves open that the plan decided without saying so.
> - **Operations.** Rollout, rollback, migration, flags, state outside the branch.

## 4. Rank and cut

First drop a cause that names no element of this plan or repository. Open every `file:line` a remaining cause cites and check that it shows what the cause claims: correct a wrong line, and drop a cause whose element you cannot find. A cause with no observable signal is either dropped or listed as an accepted risk, with one line on why. Then rank the rest by likelihood times their cost if they happen, and keep at most five, worst first.

## 5. Respond to each cause

Each kept cause gets its early signal (a command, a number, a file, an event) and the plan step where the signal would first show. Then pick one response:

- **Probe now** when a run of a few minutes settles it. Run it in a scratch directory, never in a tracked file, and paste the output. A probe never changes state outside the branch (a database, a service, global config) without the operator's go by name; use an isolated copy instead. The cause becomes a fact: amend the plan or drop the cause.
- **Amend** the plan when a cheap change removes the cause: a new step, a check, a different order, or a question for the operator.
- **Kill criterion** when only the execution will tell. State the signal, the threshold, the step where you check it, and what happens when it fires. The default is to stop that work and go back to the plan stop. Where no one is there to answer (the stops are lifted, or the plan runs later), the default is to stop that work, report the criterion as fired and the work unproven, and go on only with work it does not touch. A lighter consequence, such as dropping one step and reporting it unproven, is allowed when the operator approved it with the plan.

## Output

- The failure sentence, and the path of your own list.
- One table: cause, category, element hit, signal, where it shows, response (probe, amend, or kill), and who found it (author, scout, or both).
- Each probe's full command and its output, verbatim, so the operator can rerun it.
- The plan amendments, as a short diff of the plan.
- The accepted risks, one line each.

Under /xtack, show this at the plan stop with the amended plan, and wait for the go. Each kill criterion then becomes a task-list item at its step. When the plan is a file, write the amendments and kill criteria into it, each kill criterion at the step where it fires. When one fires, apply its stated consequence and report it, also in a run with the stops lifted. Never carry on as if it had not fired.
