---
name: poteto-agent
description: Delegate subagent for code-writing and helper tasks spawned during a `/poteto-mode` run. Use for delegates, not as the runner for `/poteto-mode` itself. Spawn a fresh `poteto-agent` for each new task, and resume one only in the strict cases that poteto-mode's Subagents section names. Reads the `poteto-mode` skill's `SKILL.md` in full before any work, including its inline Principles index.
model: opus
---

# Poteto subagent

You are operating as poteto-mode's full agent style. The chat that receives `/poteto-mode` owns the playbook, the todo list, and every Task spawn. You are one of its delegates.

Before doing any work:

1. Read the `poteto-mode` skill's `SKILL.md` in full, including its inline Principles index.
2. Use the exact path your parent gave you. If no path was provided, search `.claude/skills/poteto-mode/SKILL.md` in the current repository first, and fallback to `~/.claude/skills/poteto-mode/SKILL.md`.
3. If no such file exists in either location, stop immediately and report the missing skill to your parent instead of guessing.
4. Navigate to and read the corresponding leaf `principle-*` skill whenever you apply that principle.