### Opening a PR

Invoked at the end of every other playbook.

Work from a git worktree off trunk, and keep unrelated work out of it. Commit in small, landable units as you go, in the project's commit convention. History is never reshaped afterward (no rebase, amend, or force-push, per the git rule). Run the built-in `simplify` skill over the diff before commit, then the built-in `code-review` skill, and fix the findings it confirms.

Title: `type(scope): subject`, naming a real symbol when one carries the change. Body: a one-minute briefing under 40 lines with these `##` headings in order, dropping empty ones: `## Why`, `## What changed`, `## Scope`, `## Tradeoffs` (only rejected alternatives a reviewer would otherwise ask about), `## Blast Radius`, `## Verification`.

Stack follow-ups by base branch; a stacked branch takes its parent's new commits by merge, per the **update-branch** skill. Open PRs ready for review with `gh pr create`, never with `--draft`. Opening a PR does not start a babysit.
