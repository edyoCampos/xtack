### Authoring or modifying a skill

**You own the skill's voice.**

1. Use the `skill-creator` skill to draft the skill, write its test prompts, and run its eval loop. A personal skill goes in the xtack repo's `skills/` folder, then `./link.sh`. A project skill goes in the repo's `.claude/skills/`.
2. Validate the skill: frontmatter has `name` and `description`, every field is one the official skills docs list (https://code.claude.com/docs/en/skills), referenced files exist, cross-skill links resolve.
3. Test cases if structural. Skip if subjective.
4. Run **Opening a PR** when the skill lives in a repo that takes PRs. In the xtack repo, commit on `main`.

When in doubt, delete. Keep only prose that changes a decision. Tell it to do the thing and skip the reason. Explain only when the rule is confusing without one. Match tone to scope. Point at structural sources (types, READMEs, config) per the **encode-lessons-in-structure** principle. Delegate to other skills by path. Don't restate. A workflow you keep hitting but isn't captured → propose a new skill.

**Reply:** summary of the skill, key design decisions, validation notes.
