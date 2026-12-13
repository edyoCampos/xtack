---
paths:
  - "**/*.{js,jsx,mjs,cjs,ts,tsx,mts,cts}"
  - "**/package.json"
---

# JavaScript and Node

- **Versions first.** Read the Node version from `engines`, `.nvmrc`, `.node-version`, or `node -v`, and use only APIs that version has. Check the versioned docs when unsure.
- **Package manager from the lockfile.** `pnpm-lock.yaml` means pnpm, `package-lock.json` means npm, `yarn.lock` means yarn, `bun.lock` means bun. Never add a second lockfile. Run scripts through the project's manager.
- **Module system.** Follow `"type"` in `package.json` and the file extension (`.mjs`, `.cjs`). Don't mix `require` and `import` in one module. ESM relative imports need the file extension.
- **Built-ins.** Import them with the `node:` prefix. Prefer built-ins (`fetch`, `node:test`, `node:fs/promises`, `AbortController`) over a new dependency when the Node version has them.
- **Async.** Await or return every promise. No floating promises. Give network calls a timeout with `AbortSignal.timeout()` or an `AbortController`.
- **Errors.** Throw `Error` objects, never strings. Wrap with `new Error(msg, { cause })`. Never swallow an error silently.
- **Boundaries.** Validate env vars, request bodies, and parsed JSON once at the edge with the repo's schema library.
- **Processes.** Use `execFile` or `spawn` with an argument array. Never build a shell command from input.
- **Tests.** Use the repo's runner (vitest, jest, or `node:test`) and test behavior, not internals.

## Sources

When unsure, check these instead of relying on memory:

- Node API, current: https://nodejs.org/docs/latest/api/ (for a major version: `https://nodejs.org/docs/latest-v<major>.x/api/`)
- Modules: https://nodejs.org/api/esm.html and https://nodejs.org/api/packages.html
- Test runner: https://nodejs.org/api/test.html
- Security: https://nodejs.org/en/learn/getting-started/security-best-practices
- JavaScript language: https://developer.mozilla.org/en-US/docs/Web/JavaScript
- npm: https://docs.npmjs.com/ · pnpm: https://pnpm.io/motivation · vitest: https://vitest.dev/guide/ · zod: https://zod.dev/
