---
name: why
description: Find out why code is the way it is, from the record, in a forked read-only agent. Use for "why does X work this way", "why did we pick Y", design rationale, regressions, postmortems, or data-backed thresholds. Returns a cited read on decisions and tradeoffs. For runtime behavior, use how.
argument-hint: "[what to explain the reason for]"
context: fork
agent: xtack-scout
---

# Why

Find out why this is the way it is:

$ARGUMENTS

Answer in the language of the question above, with repo-relative `file:line` paths.

Answer from the record, not the code. Read the commits and PR discussions that introduced the target and each later change (`git log -L`, `git log -S`, `git blame`, `gh pr view <n> --comments`), and other sources if the trail is thin, such as linked issues and design docs. Cite what the authors wrote. Mark your own inferences as inferences. Say what the record does not answer.
