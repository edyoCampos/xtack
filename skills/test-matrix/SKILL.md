---
name: test-matrix
description: "Design the case matrix a change's tests must cover (happy path, invalid input, limits, errors), pick each case's test layer from the project's architecture, then gate the finished suite with a script and a sabotage pass. Use for /test-matrix, and under /xtack at the plan stop when the run will write or change tests."
disable-model-invocation: true
argument-hint: "[behavior or change]"
---

# Test matrix

The **tdd** skill runs the test-first cycle. This skill decides which cases the tests must cover, before any test exists, and then checks the finished suite. It rests on the **prove-the-suite** principle: read `${CLAUDE_SKILL_DIR}/../xtack-principles/prove-the-suite.md` before you start.

## 1. Scope

The matrix covers the behavior this change adds or alters, and nothing else. Name that behavior in one sentence. Untouched behavior next to it is out of scope, even when its tests are thin. Every case the ticket or the user names is a row, even one today's callers cannot reach.

## 2. Capture base coverage

Before the first edit, if the project has a coverage command, run it and save its lcov output in the run's scratch directory as the base. Most runners write lcov or convert to it: Jest and Vitest (`--coverage` with the lcov reporter), c8 and nyc, `coverage lcov` for Python, `cargo llvm-cov --lcov`, and Go through a converter. With no coverage tool, skip this step. The gate reports coverage as unmeasured.

## 3. Build the matrix

Copy `${CLAUDE_SKILL_DIR}/references/matrix-template.tsv` to the run's scratch directory. It stays out of the repository. One row per case:

| Column | Value |
| --- | --- |
| `id` | `TM-1`, `TM-2`, … |
| `category` | `happy`, `invalid`, `limit`, or `error`. Each of the four needs at least one row. |
| `technique` | The technique that produced the row (see below). |
| `case` | The concrete input or state. |
| `expected` | The observable result, derived from the requirement and never from the code. |
| `layer` | `unit`, `integration`, `contract`, or `e2e` (see step 4). |
| `test` | `path/to/test-file::the test's name as written in the source`, relative to the repo root. |
| `status` | `test`; `effect` when what an outside system receives is the behavior, so assertions on a mock's calls are the point; `out` when the case is deliberately left untested. |
| `note` | Required for `out`: why, and who covers it instead. Required when the layer is higher than the row needs. |

Produce the rows with the techniques in `${CLAUDE_SKILL_DIR}/references/case-design.md`: equivalence partitioning, boundary values, decision tables, state transitions, pairwise, property-based, and error guessing. When the domain or a technique's rule is unfamiliar, read the current source in `${CLAUDE_SKILL_DIR}/references/sources.md` instead of trusting memory.

An `out` row is a decision the operator sees, not a hiding place. A category with no real case still gets an `out` row that says why: a pure function has no I/O error to handle.

## 4. Pick each row's layer

Follow `${CLAUDE_SKILL_DIR}/references/test-layers.md`. Pyramid, honeycomb, and trophy are shapes to pick from by where the risk lives in this project, not defaults. Take the narrowest layer that can observe the row's behavior, and prefer layers the project already has a harness for. A missing harness is a cost to name at the plan stop, not to build unasked.

## 5. Show it

Under /xtack, the matrix goes in the plan at stop 1, as a table, with the cases left out and their reasons. The operator cuts, adds, or moves rows there. No test is written before that reply. When the stops are lifted (an autonomous run, or the operator said not to stop), put the matrix in the reply or the decision log and go on. Run alone, show the matrix and wait for the go.

## 6. Write the tests

- **Bug fix:** run the **tdd** skill first. It shows its focused regression test failing before the fix and passing after it. Commit that test before the fix, as the Bug fix playbook stages it, then write the remaining rows in a later commit. That is the sibling coverage tdd defers until the regression path has landed.
- **Feature:** write each row's test before the code that makes it pass, and watch it fail for the intended reason.
- Fill each row's `test` column as you go. Name the test after the case, not after the function.

A row whose behavior already works passes on its first run, so it has no failing-before evidence. Step 7 supplies that evidence.

## 7. Sabotage

A test that passes is not proof that it can fail. Commit the work, then break the code on purpose:

1. If the project has a mutation tester (Stryker, mutmut, cargo-mutants, PIT, or another listed in `sources.md`), run it on the changed files only.
2. Otherwise, write up to three mutants per changed function, on the lines this change touched: move a boundary (`>` to `>=`), negate a condition, drop a side effect or return early, swap a constant. Apply one at a time, run the suite, then `git restore` the file. Never mutate a file with uncommitted work.
3. A mutant that survives is a missing row or a test too loose to see the break. Add or tighten the row, then rerun that mutant. A mutant that changes nothing observable (an equivalent mutant) gets one line in the report saying so.

Report each mutant, the line, and the test that killed it.

## 8. Gate

Commit first: the gate judges what will be sent, and a working tree that differs from HEAD fails it. Under /xtack, run it before stop 2. Run alone, run it before you report. From the repo root:

```bash
${CLAUDE_SKILL_DIR}/scripts/check-test-quality.sh \
  --matrix <scratch>/test-matrix.tsv --base <base branch> \
  --test-cmd "<the project's own test command, in a mode that prints test names>" \
  [--base-lcov <scratch>/base.lcov --head-lcov <fresh lcov>]
```

The test command must print each test's name: `node --test`, `pytest -v`, `go test -v ./...`, `jest --verbose`, or the project's equivalent. The gate reads that output to prove each row's test ran and was not skipped. It judges the tests the matrix names and the tests this change added or edited, never untouched ones.

It fails (exit 1) on a malformed matrix or a missing category, a row whose test does not exist, did not run, or was skipped, a test with no assertion, a test that only asserts mock calls without an `effect` row, a drop in line coverage of a changed source file, a red suite, and a dirty tree. It reads assertions in JS/TS, Python, and Go test files, in their common styles. A test file in another language is `UNCHECKED`, and the gate exits 3: review those tests by hand against `${CLAUDE_SKILL_DIR}/references/anti-patterns.md` and say so in the report. Coverage it cannot match to a file is `UNMEASURED`, which does not fail. Fix each `FAIL` in the code or the tests. Change the matrix only when the operator agrees the case changed. Paste the output verbatim.

The gate tests itself with `${CLAUDE_SKILL_DIR}/scripts/selftest.sh`. Run that after you change the gate.

## Output

- The behavior in scope, in one sentence.
- The matrix as a table, the `out` rows with their reasons, and each layer choice that needed a note.
- The sabotage table: mutant, line, killed by, or why it is equivalent.
- The gate output, verbatim.
- Anti-patterns from the reference that the gate cannot see, found or ruled out by reading the new tests.
