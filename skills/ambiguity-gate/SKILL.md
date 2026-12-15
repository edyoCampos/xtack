---
name: ambiguity-gate
description: "Before any code, find where the request can be read two ways, look the answer up, and stop to ask a short question when the readings behave differently and a wrong guess is costly. Low-impact gaps get a visible, declared assumption. Use for /ambiguity-gate, or at the start of /xtack when the ask has a rule, a limit, or an edge case left open."
disable-model-invocation: true
argument-hint: "[task]"
---

# Ambiguity gate

Run this on the request, before the diagnosis and before any code. When there is no gap, say so in one line and stop: a clear request gets no questions. It stops the agent from filling a gap in the request with a private guess. Its neighbors work later: **interrogate** attacks code or a design that already exists, and **blast-radius** measures what a concrete change breaks. This skill acts while the request is still being read.

Its method rests on the sources in `${CLAUDE_SKILL_DIR}/references/sources.md`. Adapt the categories and thresholds to the project.

## 1. Look it up first

For each doubt, search before you ask: the request itself, `CLAUDE.md` and `AGENTS.md`, the code and tests the task touches, the docs and the ticket. A gap the project already answers is not a gap. Cite where you found the answer.

## 2. Find the gaps

Read the request for what a different reader would take another way. Name each gap in one line and give it a category. These come from Berry, Kamsties and Krieger, plus the completeness and verifiability checks of ISO/IEC/IEEE 29148:

- **Vague.** A term with no measurable limit ("fast", "large", "soon").
- **Reference.** A pronoun or a noun phrase that points to more than one thing.
- **Scope or coordination.** What an "and", an "or", or a modifier covers: per item or per order, before or after another step.
- **Missing case.** An empty input, a limit, a failure, or a state the request never mentions (not complete).
- **No check.** No way to tell, from a run, whether the result is right (not verifiable).

If the project has its own vocabulary for this, use that.

## 3. Ask or assume

For each gap, build two concrete readings and run the same example through both: an input, and the output each reading gives. A gap is **high impact** when the outputs differ in behavior a user or caller can observe, and a wrong guess would cost more than a local edit to fix. It also counts as high impact when it touches money, stored data, security, or a contract other code relies on. Anything else is **low impact**.

- **High impact: ask.** Stop and put the question to the operator.
- **Low impact with an obvious project default: declare.** State the assumption in one line and go on. Never silently.
- **A fork a run can settle:** prototype it per `${CLAUDE_SKILL_DIR}/../xtack/playbooks/prototype.md` and report what you observed. Do not ask.

A gap that is neither clearly high nor clearly low is high. Each high-impact gap is its own short question, never bundled with another. Ask at most five, ranked by cost of a wrong guess. A high-impact gap past the fifth stays in the table as high impact and open, and goes under what stays unproven. Never label it low or declared.

## 4. Ask

One block, in the operator's language. Each question has:

- the gap, in one sentence;
- the same example run through each reading, as input and output;
- lettered options, with your default marked;
- why it matters, in one line.

End with the reply shortcut: "answer with letters, or say `defaults` to proceed on the marked ones". Then stop. Do not edit, and do not start any step that depends on an answer, until the operator replies. A reply of `defaults`, or the operator naming assumptions to proceed on, ends the pause.

When no one can answer (the stops are lifted or the run is unattended), do not wait and do not build on a guess. Report each high-impact gap as an open question, and write or commit no code that depends on how it is read. Go on with the work it does not touch: the parts of the task with no gap, and tests for what the request already fixes. Mark everything that rests on an open gap as unproven. When nothing is left that the gaps do not touch, stop and report the open questions as the result, not the task as done.

## Output

A table: gap, category, readings with their example outputs, impact (high or low, nothing between), resolution (found in the project, answered, declared, or open), and where it was found or who answered. Under /xtack, the plan at stop 1 carries this table, so the approved plan already holds the clarifications. Each declared assumption is also a line under what stays unproven.
