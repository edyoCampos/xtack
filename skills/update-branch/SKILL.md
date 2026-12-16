---
name: update-branch
description: Bring what landed on the base (usually develop) into a feature branch, merge-only and safely, then push only that branch. Never rebases, never force-pushes, never merges the PR. Use for /update-branch, or when a PR is behind its base or has conflicts.
argument-hint: "[branch] [base]"
disable-model-invocation: true
---

# Update branch

Update `<branch>` with what entered `<base>` (usually `develop`), safely. Arguments: $ARGUMENTS. With no branch given, use the current branch; with no base, use the PR's base (`gh pr view --json baseRefName`) or `develop`.

## What this task is

- It updates `<branch>`: what is on `<base>` comes into `<branch>` (direction `<base>` → `<branch>`).
- `<base>` does not change. The PR stays open, only updated and without conflicts.
- The merge runs with git on this machine, and the push goes only to `<branch>`.

## What this task is not

- It is not merging the PR. Never click or call the PR's merge on GitHub (no `gh pr merge`, no merge API).
- It is not taking `<branch>` into `<base>`. Never run `git merge <branch>` while on `<base>`.
- Never push to `<base>`, stage, or main.
- The reviewer merges the PR into `<base>`, after review and green CI.

## Rules

- Merge only. Never rebase, `reset --hard`, `commit --amend`, `push --force` or `--force-with-lease`, or anything else that rewrites history.
- Never checkout or commit directly on `<base>`, stage, or main.
- Delete nothing without first showing what would be deleted.
- If `<branch>` belongs to someone else, stop and confirm with the user before the push.
- Scratch files only in the run's scratch directory (`rules/scratch.md`), never inside the repository.

## 1. Check the state

- `git status --short`. If there is an uncommitted local change, stop and tell the user what it is. Do not stash or discard anything on your own.
- `git fetch --prune`.
- `git log --oneline -1 origin/<branch>` and `git log --oneline -1 <branch>`. Local and remote must be on the same commit. If the local branch has commits the remote lacks, or the other way around, stop and show them.

## 2. See what will enter `<branch>`

- `git log --oneline <branch>..origin/<base>`: the base commits not yet on the branch.
- `git merge-tree --write-tree --name-only --messages origin/<base> <branch>`: the conflict preview, touching nothing.
- If the base brings a database migration, confirm the branch's migration still has a timestamp after every migration on the base.

## 3. Keep a way back

- `git branch backup/<branch>-$(date +%Y%m%d%H%M) <branch>`. Local only, never pushed.

## 4. Bring `<base>` into `<branch>`

- `git checkout <branch>`, then confirm with `git branch --show-current`: it must be `<branch>`, never `<base>`.
- `git merge --no-ff origin/<base>`, with git's default message ("Merge remote-tracking branch 'origin/<base>' into <branch>").
- No conflict: go to step 6.

## 5. Resolve conflicts

- For each conflicted file, read both sides and understand what each does before editing. Keep both behaviors. Never resolve with `--ours` or `--theirs` on a whole file without a stated reason.
- In API contracts, docs, and lists (routes, functions, permissions), union both versions without losing lines.
- If both sides cannot be kept, stop and explain the conflict to the user.
- To give up midway, `git merge --abort`. Never reset.
- When done: `git diff --check` (no `<<<<<<<` markers left), `git add` the resolved files, and `git commit` with the default merge message.

## 6. Validate before the push

- Run everything the branch touches: front-end tests, lint, and build; API tests; database tests on a throwaway database if there is a migration.
- If something fails because of the update, fix it in a separate commit after the merge, with the project's commit convention.
- Attribution grep: `git log origin/<branch>..HEAD --format=%B | grep -i -E "co-authored|generated with|claude|anthropic"` must print nothing.

## 7. Publish only `<branch>`

- `git push origin <branch>`, without force. If the push is refused because the remote moved, do not force: go back to step 1.
- If there is a PR, only check it, never merge: `gh pr view <n> --json mergeable,mergeStateStatus` and `gh pr checks <n>`. It should be `MERGEABLE` with green CI.
- If the PR text mentions a conflict, a dependency, or test counts that changed, update the text.
- The PR stays open. Do not merge it.

## 8. Clean up

- With the push confirmed and CI green: `git branch -d backup/<branch>-...` (only `-d`, never `-D`).
- `git status --short` must show a clean tree.

## Short report

The branch commit before and after, the base commits that came in, each conflict and how it was resolved, the test counts, the push result, and the PR state (open, mergeable, CI). Confirm that `<base>` was not changed.
