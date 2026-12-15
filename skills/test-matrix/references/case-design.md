# Case design techniques

Each technique turns a requirement into rows of the matrix. Names and coverage rules follow the ISTQB CTFL v4.0.1 syllabus, chapter 4 (see `sources.md`). Pick by the shape of the input and the rule, not by habit.

| Shape of the behavior | Technique | Matrix category it mostly feeds |
| --- | --- | --- |
| An input with classes the code treats alike | Equivalence partitioning | happy, invalid |
| An ordered input with a threshold or range | Boundary value analysis | limit |
| Several conditions that combine into one outcome | Decision table | happy, error |
| An object or flow whose answer depends on history | State transition | happy, invalid, error |
| Many parameters, each with few values, interacting | Pairwise | happy, invalid |
| A rule that must hold for every input of a type | Property-based | any |
| Dependencies that fail, time out, or return garbage | Error guessing | error |

## Equivalence partitioning (CTFL 4.2.1)

Split each input, output, configuration value, or time value into partitions the code should treat the same way. One case per partition, invalid partitions included. Partitions must not overlap. With several inputs, the minimum is each partition of each input at least once ("each choice").

Example, a coupon percentage from 1 to 50: valid `{1..50}`, invalid `{≤0}`, invalid `{>50}`, invalid `{not a number}`. Four rows.

## Boundary value analysis (CTFL 4.2.2)

Only for ordered partitions. Bugs cluster where a boundary was misplaced or dropped.

- **2-value:** the boundary and its nearest neighbor in the next partition.
- **3-value:** the boundary and both neighbors. Use it when the comparison operator itself is the risk: `x ≤ 10` written as `x == 10` passes 2-value (10, 11) and fails 3-value at 9.

Example, free shipping above R$200 (cents): 3-value gives 199.99, 200.00, 200.01. The requirement says "above", so 200.00 pays shipping. Derive every expected value from the requirement, never from the code.

## Decision table (CTFL 4.2.3)

Write the conditions as rows and each feasible combination as a column, with the expected action. Each feasible column is one case. Drop infeasible columns and say why. Merge columns where a condition does not change the outcome. The table also shows where the requirement is silent: ask before you guess.

## State transition (CTFL 4.2.4)

Draw the states and the events that move between them, as a table. Cover every valid transition at least once. Add one case per invalid transition the system must refuse (an empty cell in the table): paying an order that was cancelled, shipping one that was never paid.

## Pairwise

When parameters interact and the full product is too large (browser × locale × plan × currency), cover every pair of values at least once. Generate the set with a tool such as PICT instead of by hand. Add the full combination for the pairs the risk analysis marks as critical.

## Property-based

When a partition is too large to enumerate (all strings, all lists), state a property that holds for every input, such as round-trip `parse(format(x)) == x`, idempotence, or an order invariant. Let the project's generator search for a counterexample: fast-check (JS/TS), Hypothesis (Python), `testing/quick` or rapid (Go), proptest (Rust). Use one only if the project has it or the operator agrees to add it. The matrix row names the property, and the test is the property test.

## Error guessing (CTFL 4.4.1)

From experience and the code's dependencies, list what goes wrong: timeouts, empty responses, duplicates, partial writes, retries, clock skew, permission denied. Each one the code must handle is an `error` row. One it does not handle becomes an `out` row, and the note says who handles it.
