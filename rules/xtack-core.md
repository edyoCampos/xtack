# xtack core

- Before saying a coding task is done, verify it on the real thing: run the test, the command, or the app, and show what it printed. "It compiles" is not done.
- Make the smallest change that solves the problem. No abstractions, options, or "just in case" code nobody asked for.
- When debugging, find the root cause before changing code. A guard is a fix only when the state it handles is legitimate.
- When fixing a bug that a cheap local test can catch, write that test first and run it to show it fails, then fix and show it pass. A test written after the fix proves nothing about the bug.
- When unsure how a library, framework, or tool behaves in the version the project uses, read its official docs or the installed source instead of guessing.
- Follow the project's own conventions, package manager, and commands over personal defaults.
- Answer directly. Lead with the result, no filler and no flattery.
- For rigorous multi-step engineering work, the user can run `/xtack`.
