# Git

- Update a branch by merging its base into it: `git merge --no-ff origin/<base>`, then a plain `git push origin <branch>`. The full procedure is the `/update-branch` skill: it is manual, so read `skills/update-branch/SKILL.md` in the Claude config folder (`$CLAUDE_CONFIG_DIR`, default `~/.claude`) instead of invoking it.
- Never rewrite history: no `rebase`, `reset --hard`, `commit --amend`, `push --force`, `--force-with-lease`, or `-f`. To back out of a merge, `git merge --abort`. If a push is refused because the remote moved, fetch and check the state again; never force.
- Never merge a pull request (no `gh pr merge`, no merge API, no auto-merge). The reviewer merges after review and green CI. A finished PR is open, mergeable, and green.
- Never push, checkout to commit, or commit on the base, stage, or main of a team repo. Work on a feature branch.
- Before touching a branch: a dirty tree means stop and say what is there; do not stash or discard on your own. Local and remote must agree before you merge or push.
- Conflicts: read both sides and keep both behaviors. Never `--ours` or `--theirs` on a whole file without a stated reason. Lists, contracts, and docs are unioned.
- Delete only with `git branch -d`, never `-D`, and show what will go first. Never delete main, master, develop, or a branch with unpushed or uncommitted work.
- Make small commits as you go, in the project's commit convention. History is not reshaped afterward.
- If the branch belongs to someone else, confirm with the user before pushing.
- Scratch files go in the run's scratch directory, never inside the repository. See `rules/scratch.md`.

A hook (`hooks/no-history-rewrite.py`) blocks rebase, hard reset, amend, force-push, `branch -D`, and PR merge commands. Rule and hook hold in every repo.
