---
paths:
  - "**/*.{ts,tsx,mts,cts}"
---

# TypeScript

Check the project's TypeScript version (`package.json`, `npx tsc -v`) and `tsconfig.json` before you use a newer language feature or compiler option.

| Rule | Summary |
|------|---------|
| Discriminated unions | Model variants with a `kind` literal discriminant so impossible states can't be represented. No optional-field bags. |
| Branded types | Brand primitives with `& { readonly __brand: "X" }` so they can't be mixed up. A brand comes from a verifying type guard (`input is AgentId`), never from `as`. |
| Constructive modeling | Build the shape so the illegal value can't be constructed: `[T, ...T[]]` for non-empty, `start` plus `duration` for a range. |
| Simplest total type | Keep `T[]` while every operation on it stays total. Strengthen only where the loose type forces `!`, a cast, or a "should never happen" throw. |
| `unknown` over `any` | External data is `unknown` until parsed. |
| Schemas before guards | Use the repo's runtime schema library (zod, valibot, or similar) and infer the type from the schema before hand-writing a guard. |
| No `as` casts | Cast only after validation. Prefer `satisfies`, which checks without widening. |
| Narrowing order | Discriminant switch, then `in`, then `typeof` or `instanceof`, then a user-defined guard, then `as`. |
| Honest guards | A type guard must verify its claim. Name it `isX` or `hasX`. |
| Exhaustiveness | `const _exhaustive: never = x;` in default arms, so a new variant fails the build. |
| Boundary validation | Parse where data crosses in (HTTP, env, files, `JSON.parse`) into a named domain type. Trust types inside. |
| Derived types | Reach for `Pick`, `Omit`, `Parameters`, `ReturnType`, `Awaited`, `typeof` before declaring a new interface. |
| Object args | Pass an object, not positional arguments, except on hot paths. |
| Real tests | Don't mock what you can run. Mock only what you can't run locally. |
| No stray logging | No `console.log` in shipped code. Use the project's logger with enough context to debug. |

Examples for each rule: `~/.claude/skills/xtack/references/typescript-patterns.md`.

## Sources

When unsure, check these instead of relying on memory:

- Handbook: https://www.typescriptlang.org/docs/handbook/intro.html
- tsconfig reference: https://www.typescriptlang.org/tsconfig/
- What changed in each version: https://www.typescriptlang.org/docs/handbook/release-notes/overview.html
