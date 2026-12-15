# Choosing the test layer

The layer is a decision per matrix row, made from the project's architecture. No shape is the default.

## Layers

- **Unit:** one function, class, or module in process. Collaborators are real when cheap, faked when they are I/O.
- **Integration:** the code with its real neighbors: database, file system, queue, framework routing. For a service, it calls the service's own API and checks its response and the state it left behind.
- **Contract:** the agreement between two services, checked on each side without running both, for example consumer-driven contracts with Pact.
- **End to end:** the deployed system through its real entry point (browser, CLI, public API), with real dependencies.

## Shapes

- **Pyramid.** Many unit tests, fewer integration, few end to end. Higher layers are coarser, less isolated, and slower (CTFL v4.0.1, 5.1.6, after Cohn). Fits code whose risk is in logic: a library, a domain core, a parser, a pricing engine.
- **Honeycomb.** Mostly integration tests, a few tests of implementation detail, and few or no tests across services (Spotify, 2018). Fits a service with thin logic where the risk is in the wiring: SQL, serialization, HTTP, messaging. Unit tests there mostly repeat the mocks.
- **Trophy.** Static checks at the base, then unit, a wide band of integration, then a little end to end (Dodds). Fits a UI app, where component tests that render with real children catch more than isolated units.

## Pick the layer for each row

1. Find where the row's risk lives. A calculation or rule → unit. A query, a mapping, a framework hook, or a serialization → integration. A message another team's service consumes → contract. A flow that only breaks when every part runs together → end to end.
2. Take the narrowest layer that can observe the behavior the row names. A rule you can only observe through the database belongs in an integration test.
3. Follow the project's existing suite. If it already has integration tests against a test database, a new integration row costs little. A layer the project lacks costs a harness. Name that cost at the plan stop instead of building it unasked.
4. Read the architecture from the code, not from labels: count the lines of logic against the lines of I/O glue in the files the change touches. A service whose changed files are mostly glue leans honeycomb, even if the repo says "domain".
5. Write the layer in the matrix. When you pick a higher layer than the row needs, say why in the note.

Azure's Well-Architected testing guidance and the AWS Well-Architected reliability questions (REL12) both warn against one standard strategy for every workload. See `sources.md`.
