### Autopilot-stack

Run the Autopilot-full playbook with PRs stacked on each other.

1. **Stack a PR only when it builds on another PR.** This is the one exception to Autopilot-full step 3. Base the PR on the other PR's branch in place of trunk, per `playbooks/opening-a-pr.md`.
2. **Keep the stack current by merge.** Each PR's branch takes its parent's branch, and the stack root takes trunk, per the **update-branch** skill, bottom-up. A new head on a lower PR flows up the same way. A PR whose diff against its parent is unchanged keeps its verdict.
3. **Stop at verified,** like Autopilot-full step 5, and hand the stack to the reviewer bottom-up.

**Reply:** list each PR with its verdict, head, and state.
