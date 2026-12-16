# Sources for ambiguity-gate

What each source gave the skill, and what it did not.

- **ISO/IEC/IEEE 29148:2018, requirements engineering.** Lists unambiguous, complete, and verifiable among the characteristics of a well-formed requirement. These give the skill its "missing case" and "no check" categories and its definition of a relevant gap: the request can be read two ways with different behavior. Cited from secondary summaries, because the standard is paywalled.
- **Berry, Kamsties, Krieger, "From Contract Drafting to Software Specification: Linguistic Sources of Ambiguity" (2003)**, https://cs.uwaterloo.ca/~dberry/handbook/ambiguityHandbook.pdf. Splits linguistic ambiguity into lexical, syntactic (attachment, coordination), semantic, and pragmatic (anaphora included), plus generality and vagueness. The skill's "vague", "reference", and "scope or coordination" categories map to vagueness and generality, pragmatic ambiguity (anaphora), and syntactic coordination.
- **Kamsties, Berry, Paech, "Detecting Ambiguities in Requirements Documents Using Inspections" (2001)**, https://www.cas.mcmaster.ca/~lawford/papers/wise01/KamstiesBerryPaech.pdf. Ambiguity depends on who reads the text, so the skill tests each gap by running one example through two readings.
- **Matt Wynne, "Introducing Example Mapping", Cucumber blog**, https://cucumber.io/blog/bdd/example-mapping-introduction/. Rules, examples, and questions. A concrete example exposes a gap, and a question nobody can answer is recorded and moved on. This is the source for the question format and for the open-question path when no one can answer. A map with many open questions means the work is not ready.
- **Bill Wake, "INVEST in Good Stories, and SMART Tasks" (2003)**, https://xp123.com/invest-in-good-stories-and-smart-tasks/. A good story is testable and can be estimated. A request that cannot be checked or sized is not ready to build.
- **Skills that ask before implementing.**
  - `ask-questions-if-underspecified`, Trail of Bits, https://github.com/trailofbits/skills. Few questions, lettered options, a marked default, a pause until the answer or an approval of stated assumptions. Removed upstream on 2026-08-03, and the repository history keeps the text.
  - `requirements-clarity`, softaworks agent-toolkit, https://tessl.io/skills/github/softaworks/agent-toolkit/requirements-clarity/review. Clarification in rounds, with a score. A score needs a rubric for each project, so this skill uses a yes or no impact test instead.
  - `ambiguity-detector`, https://tessl.io/registry/skills/github/santosomar/general-secure-coding-agent-skills/ambiguity-detector/review. Flags weak words, dangling references, and conflicting readings.

