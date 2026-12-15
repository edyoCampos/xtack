# Test anti-patterns

Each pattern names what it looks like, what it costs, the fix, and whether the gate catches it. The gate is `../scripts/check-test-quality.sh`. A pattern the gate cannot see is a review item at the send stop.

## Happy path only

- **Looks like:** every test feeds valid input and asserts success. No limit, invalid input, or failure case.
- **Costs:** the bugs live at the edges the suite never visits. The suite stays green while the threshold is off by one.
- **Fix:** build the matrix first. Each of the four categories gets a row or an `out` row with the reason.
- **Gate:** `MATRIX` when a category is missing. `MISSING`, `NOT-RUN`, or `SKIPPED` when a row has no test that runs.

## Mock that replaces the logic under test

- **Looks like:** the test stubs the function or module that holds the rule, then asserts that the stub was called or returned its canned value.
- **Costs:** the test checks the mock's setup, not the code. Break the rule and the test still passes.
- **Fix:** fake only I/O at the boundary (network, clock, disk, queue). Run the real logic. When what an outside system receives is the behavior, assert on that call and mark the row `effect`, as the **test-behavior-not-implementation** principle (`../../xtack-principles/test-behavior-not-implementation.md`) allows.
- **Gate:** `MOCK-ONLY` when every assertion in a test is about mock calls and no `effect` row names it. A test that stubs the logic and then asserts a value passes the gate. The sabotage step catches it.

## Assertion on implementation detail

- **Looks like:** asserts on private helpers, internal call order, intermediate data, or the exact error message.
- **Costs:** fails on every refactor that keeps behavior, so people learn to update tests blindly.
- **Fix:** apply the **test-behavior-not-implementation** principle (`../../xtack-principles/test-behavior-not-implementation.md`). Assert what a caller can observe. Assert the error type callers branch on.
- **Gate:** not caught. Review item.

## Dependence on time or unrelated global state

- **Looks like:** reads the real clock, sleeps, depends on test order, on a shared module-level variable, on the machine's timezone or locale, or on data another test left behind.
- **Costs:** flaky results. A red run nobody trusts gets rerun until green, and then real failures pass the same way.
- **Fix:** inject the clock or freeze it. Build fresh state in each test. Pin timezone and locale in the test setup. Wait on a condition, never on a duration.
- **Gate:** not caught statically. Run the new tests in a different order or several times when the runner supports it.

## Giant snapshot with no stated intent

- **Looks like:** a snapshot of a whole page, response, or object, committed without saying which part matters.
- **Costs:** any change rewrites it, reviewers approve the diff without reading it, and the snapshot pins everything and protects nothing.
- **Fix:** assert the fields the matrix row names. Keep a snapshot only when its whole content is the contract (a generated file, a wire format), keep it small, and name the intent in the test name.
- **Gate:** not caught. A snapshot assertion counts as an assertion. Review item.
