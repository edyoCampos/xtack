# Live sources

Read the current text before relying on a technique's definition or a tool's behavior. Training data goes stale. Each link below was checked on 2026-12-15.

## Standards and bodies of knowledge

- **ISTQB CTFL v4.0.1 syllabus.** Chapter 4 covers the test techniques: 4.2.1 equivalence partitioning, 4.2.2 boundary value analysis (2-value and 3-value), 4.2.3 decision tables, 4.2.4 state transitions, and 4.4.1 error guessing. Section 5.1.6 covers the test pyramid. https://www.istqb.org/wp-content/uploads/2024/11/ISTQB_CTFL_Syllabus_v4.0.1.pdf
- **ISTQB CT-TAS v1.0 (Test Automation Strategy).** Covers automation goals, resources, preparation, deployment, impact analysis, and improvement. Use it when a change sets or alters how a project automates tests. https://www.istqb.org/wp-content/uploads/2024/11/ISTQB_CT-TAS_Syllabus_v1.0.pdf
- **SWEBOK Guide v4.0, Software Testing knowledge area (chapter 5).** Fundamentals, test levels, and techniques, with testing in Agile, DevOps, and TDD. https://www.computer.org/education/bodies-of-knowledge/software-engineering
- **Azure Well-Architected, Architecture strategies for testing.** Layered test coverage, and no single strategy for every workload. https://learn.microsoft.com/en-us/azure/well-architected/operational-excellence/testing
- **AWS Well-Architected, REL12 (How do you test reliability?).** https://docs.aws.amazon.com/wellarchitected/latest/framework/rel12.html
- **universal-dev-standards, testing standards.** A language-agnostic testing standard built on ISTQB. Its coverage targets and tool picks are one team's defaults, not rules for the project in front of you. https://github.com/AsiaOstrich/universal-dev-standards/blob/main/core/testing-standards.md

## Test shapes

- **The Practical Test Pyramid** (Ham Vocke, on martinfowler.com). https://martinfowler.com/articles/practical-test-pyramid.html
- **Testing of Microservices** (Spotify Engineering, 2018), the honeycomb. https://engineering.atspotify.com/2018/01/testing-of-microservices
- **The Testing Trophy and Testing Classifications** (Kent C. Dodds). https://kentcdodds.com/blog/the-testing-trophy-and-testing-classifications

## Curated lists

Use these to find a tool for the project's own stack: a contract tester, a property-based library, a mutation tester. They list tools, so check each tool's own docs before using it.

- **awesome-test-automation:** frameworks and tools by language. https://github.com/atinfo/awesome-test-automation
- **awesome-testing:** testing resources, mostly beyond unit tests. https://github.com/TheJambo/awesome-testing

## Tools named in this skill

- Pairwise generation, PICT: https://github.com/microsoft/pict
- Contract testing, Pact: https://docs.pact.io/
- Property-based: fast-check https://fast-check.dev/, Hypothesis https://hypothesis.readthedocs.io/
- Mutation testing: Stryker https://stryker-mutator.io/, mutmut https://mutmut.readthedocs.io/, cargo-mutants https://mutants.rs/, PIT https://pitest.org/
