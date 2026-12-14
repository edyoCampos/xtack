### Opening a PR

Invoked at the end of every other playbook, and whenever the run writes PR text, even when the operator asks only to see it.

Work from a git worktree off trunk, and keep unrelated work out of it. Commit in small, landable units as you go, in the project's commit convention. History is never reshaped afterward (no rebase, amend, or force-push, per the git rule). Run the built-in `simplify` skill over the diff before commit, then the built-in `code-review` skill, and fix the findings it confirms.

**Follow the project first.** If the repo has a PR template (`.github/pull_request_template.md` or `.github/PULL_REQUEST_TEMPLATE/`), use it. If its merged PRs share a visible format or language, follow that. Otherwise use the template below, written in the operator's language.

**Title:** one plain sentence in the PR's language that says what changes, naming a real symbol when one carries the change. Add a prefix such as `feat:` only when the project's titles use one.

**Body:** a briefing the reviewer reads in about a minute. The opening has no heading. Drop every section that has nothing real to say.

```markdown
<1 to 3 sentences: the problem or card that motivates the change, and its goal. Link the card.>

## Por onde começar a leitura
<the file or the order that makes the diff make sense. Only when the diff spans several files.>

## Como testar
1. <the commands, in order>

## O que foi conferido
- testes: <X de X passando>
- <what else ran, with its numbers>

## O que vai para produção
<migrations, changes to existing data, config, or flags. Or "nada".>

## O que ficou de fora
<the rejected alternative a reviewer would ask about. Only when one exists.>

## Critérios de aceite
- [x] <criterion>: <the test, command, or output that proves it>
- [ ] <criterion>: <why it is not proven>
```

**Critérios de aceite** has one line per acceptance criterion: the card's criteria, the cases the operator named, and the cases the run found. Check a box only next to its proof. An unproven criterion stays unchecked, with the reason. Drop the section when the change has no criteria, such as a typo fix.

Stack follow-ups by base branch; a stacked branch takes its parent's new commits by merge, per the **update-branch** skill. Show the title and body at the send checkpoint (see Checkpoints in `SKILL.md`), then open the PR ready for review with `gh pr create`, never with `--draft`. Opening a PR does not start a babysit.
