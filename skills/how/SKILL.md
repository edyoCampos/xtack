---
name: how
description: Explain how code works by tracing it in a forked read-only agent. Use for "how does X work", code walkthroughs before changing something, and placement or ownership questions ("where should this live", "which module owns this", "is this the right layer"). Returns a cited mental model of the subsystem. For why it was built that way, use why.
argument-hint: "[question about the code]"
context: fork
agent: xtack-scout
---

# How

Answer this question about the codebase in the current working directory:

$ARGUMENTS

Answer in the language of the question above, with repo-relative `file:line` paths.

If the question is empty, explain the subsystem the conversation is about. If the scope is ambiguous, state your interpretation in the first line and explore that.

Write an architectural explanation for a senior engineer who is new to this area. After reading it, they should have a mental model good enough to start working in the code with confidence. Structure it as Overview, Key concepts, How it works, Where things live, and Gotchas, and drop a section that would be empty. Cite `file:line` for every claim about behavior. Mark inferences as inferences.
