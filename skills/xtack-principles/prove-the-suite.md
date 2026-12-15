# Prove the Suite, Not Just the Path

_When:_ Apply when a change adds or alters behavior and its tests are being planned, written, or judged. The suite must cover the change's case matrix, not only the path that motivated it.

A green suite proves only the cases it runs. The suite for a change covers its matrix: the happy path, invalid input, the limits, and the errors. Plan the matrix before the first test exists, because a matrix written after the tests only describes them. A category with no real case gets an explicit reason, never silence.

A test that passes without being able to fail is noise, an unchecked output in the sense of **prove-it-works**. It counts as proof only when breaking the behavior turns it red. Show that by watching it fail first, or by sabotaging the code and watching it catch the break. The **test-behavior-not-implementation** principle judges what one test asserts. This principle judges which cases the suite covers.

The layer of each test is a decision. Pick it from where the risk lives in this architecture: logic, wiring, a contract between services, or the whole flow. A pyramid, a honeycomb, or a trophy is a result of those choices, never a default.

The **test-matrix** skill turns this into steps and a gate script.
