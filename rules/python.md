---
paths:
  - "**/*.py"
  - "**/pyproject.toml"
  - "**/uv.lock"
---

# Python

## Environment with uv

Use uv when the project has `uv.lock`, or when it has no other tool. If it uses poetry, pip-tools, or plain pip, follow that and don't migrate without being asked.

- Run everything through the project: `uv run pytest`, `uv run python -m app`. `uv run` locks and syncs first. Never activate a venv by hand, and never `pip install` into a uv project.
- Dependencies: `uv add <pkg>`, `uv add --dev <pkg>` (same as `--group dev`), `uv add --group lint <pkg>`, `uv add <pkg> --optional <extra>`, `uv remove <pkg>`. Never edit `uv.lock` by hand.
- Lockfile: `uv lock` resolves. `uv lock --upgrade-package <pkg>` upgrades one package. New releases never make the lock stale by themselves. In CI or checks, use `uv sync --locked` or `uv lock --check`, which fail on a stale lock instead of updating it.
- Python version: `requires-python` in `pyproject.toml` and `.python-version` (`uv python pin`) decide it. Use only syntax and stdlib that this version supports.
- Tools: a dev tool tied to the project (pytest, mypy, pyright) runs with `uv run`. A one-off tool runs with `uvx <tool>`.
- One-file scripts: `uv init --script x.py`, `uv add --script x.py <pkg>`, run with `uv run x.py`. The shebang is `#!/usr/bin/env -S uv run --script`.

## Code

- Type hints on every public function. Use the syntax the target version allows: `list[int]`, `X | None`, and `type` aliases on 3.12+.
- Parse external data at the boundary into typed models (pydantic if the repo uses it, otherwise dataclasses or `TypedDict` plus explicit checks). No raw dicts flowing through business logic.
- Raise specific exceptions and chain them with `raise ... from err`. No bare `except:`, and no `except Exception: pass`.
- Use `pathlib` for paths. Call `subprocess.run([...], check=True)` with a list, never `shell=True` with input.
- In async code, never block the event loop. Use `asyncio.TaskGroup` (3.11+) for concurrent tasks.
- Run the repo's linters and type checker (`uv run ruff check`, `uv run ruff format`, `uv run pyright` or `mypy`) before saying done.
- Tests: pytest, assert behavior, use `tmp_path` and fixtures over mocks, `pytest.mark.parametrize` for cases.

## Sources

When unsure, check these instead of relying on memory:

- uv projects: https://docs.astral.sh/uv/concepts/projects/ · scripts: https://docs.astral.sh/uv/guides/scripts/ · CLI: https://docs.astral.sh/uv/reference/cli/
- Python docs: https://docs.python.org/3/ (for a version: `https://docs.python.org/3.<minor>/`)
- Typing: https://typing.python.org/en/latest/
- ruff: https://docs.astral.sh/ruff/ · pytest: https://docs.pytest.org/en/stable/ · pydantic: https://docs.pydantic.dev/latest/
- pyright: https://microsoft.github.io/pyright/ · mypy: https://mypy.readthedocs.io/en/stable/
