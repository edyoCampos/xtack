---
name: xtack-principles
description: Index of xtack's engineering principles (laziness protocol, fix root causes, prove it works, model the domain, type-system discipline, and more), each with when it applies and a leaf file with the full rule. Load when working under /xtack, inside an xtack agent, or when shaping, reviewing, debugging, or verifying non-trivial code.
user-invocable: false
---

# xtack principles

Each entry says when the principle applies. Before you apply one, read its leaf file in full: `${CLAUDE_SKILL_DIR}/<file>.md`, with the file named in the entry. Cite only principles whose leaf you read in this session. In your reply, name each principle that shaped a decision and the choice it changed.

## Core

- **Laziness Protocol** (`laziness-protocol`). Refactoring, sizing a diff, or tempted to add abstractions, layers, or signal threading. Bias to deletion and the smallest change that solves the problem.
- **Foundational Thinking** (`foundational-thinking`). Before writing logic: core types and data structures, scaffold-vs-feature sequencing, what concurrent actors share.
- **Redesign from First Principles** (`redesign-from-first-principles`). Integrating a new requirement into an existing design. Redesign as if it had been foundational from day one.
- **Attack the Premise** (`attack-the-premise`). Two or more fixes that share one premise have failed the same gate. Write the premise down and test it directly before another fix that assumes it.
- **Subtract Before You Add** (`subtract-before-you-add`). Sequencing an addition, refactor, or rewrite. Remove dead weight first, then build on the simpler base.
- **Minimize Reader Load** (`minimize-reader-load`). Reviewing or shaping code that is hard to trace. Count layers and hidden state, collapse one-caller wrappers, shrink mutable scope.
- **Outcome-Oriented Execution** (`outcome-oriented-execution`). Planned rewrites and migrations with explicit phase boundaries. Converge on the target architecture. Do not keep throwaway compatibility states.
- **Experience First** (`experience-first`). Product, UX, or feature-scope tradeoffs. Choose user delight over implementation convenience.
- **Exhaust the Design Space** (`exhaust-the-design-space`). A novel interaction or architectural decision with no precedent. Build 2-3 competing prototypes and compare before committing.
- **Build the Lever** (`build-the-lever`). Any non-trivial work. Build the tool that does or proves it (codemod, script, generator) instead of working by hand. The tool is what a reviewer reruns.

## Architecture

- **Model the Domain** (`model-the-domain`). Stateful logic, or code that branches a lot or repeats a shape assumption across files. Encode the domain in a structure (state machine, typed model, table, reducer) instead of scattered conditionals.
- **Boundary Discipline** (`boundary-discipline`). Wiring validation, error handling, or framework adapters. Guards at system boundaries, trust internal types, keep business logic pure.
- **Type System Discipline** (`type-system-discipline`). Designing types or a signature in a typed language. Make illegal states unrepresentable, brand primitives, parse external data at boundaries.
- **Make Operations Idempotent** (`make-operations-idempotent`). Commands, lifecycle steps, or loops that run amid crashes and retries. Converge to the same end state.
- **Migrate Callers Then Delete Legacy APIs** (`migrate-callers-then-delete-legacy-apis`). A new internal API while old callers exist. Migrate and delete in one wave.
- **Separate Before Serializing Shared State** (`separate-before-serializing-shared-state`). Concurrent actors might write the same file, branch, key, or object. Remove the sharing first.

## Verification

- **Prove It Works** (`prove-it-works`). Before declaring any task done. Verify against the real artifact, not a proxy or "it compiles".
- **Fix Root Causes** (`fix-root-causes`). Debugging. Trace each symptom to the first place the system went wrong and fix it there. A guard is a fix only when the state it handles is legitimate.
- **Sequence Work into Verifiable Units** (`sequence-verifiable-units`). Multi-step work and how you stack commits and PRs. Small units that each end in a check, verified before the next.
- **Test Behavior, Not Implementation** (`test-behavior-not-implementation`). Writing, changing, or keeping a test. Assert what users of the code can observe.
- **Prove the Suite, Not Just the Path** (`prove-the-suite`). Planning or judging the tests for a change. Cover its case matrix, not only the happy path, and choose each test's layer on purpose.
- **Explain the Number** (`explain-the-number`). Before you measure, and before you trust, report, or act on a measured number. Find what limits it and rule out that it measured something else.

## Delegation

- **Guard the Context Window** (`guard-the-context-window`). Large outputs, long files, repeated reads, fan-out planning. Route bulk to subagents and keep summaries in the main thread.
- **Never Block on the Human** (`never-block-on-the-human`). Tempted to ask "should I do X?" on reversible work between the /xtack checkpoints. Proceed, show the result, let the human course-correct.

## Meta

- **Encode Lessons in Structure** (`encode-lessons-in-structure`). You catch yourself writing the same instruction a second time. Encode it as a lint, type, runtime check, or script instead of more text.
