---
name: python
description: >-
  Use when editing, writing, or validating Python code, tests, packaging,
  pyproject.toml, Python tooling, or quality checks.
---

# Python

## Toolchain Precedence

- Treat explicit repository instructions and commands invoked by CI or project scripts as authoritative; use
  `pyproject.toml` and lockfiles as supporting evidence.
- Preserve each actively declared tool. Do not migrate or add a competing package manager, formatter, linter, type
  checker, or test runner unless asked.
- For roles the repository does not fill, default to:
  - `uv` for Python versions, environments, dependencies, lockfiles, and command execution
  - Ruff for linting and formatting (`uvx ruff check`, `uv format`)
  - `ty` for type checking (`uv check`)
  - `pytest` for tests

## uv, Ruff, and ty

- Manage projects with `uv init`, `uv add`/`uv remove`, and `uv sync`/`uv lock`.
- Run project tools with `uv run <command>`, or `uv run --locked <command>` when lockfile reproducibility matters.
- Use `uvx <tool>` for one-off checks the project does not own; ordinary code edits do not authorize adding dev
  dependencies.
- Use `uv format` / `uv format --check` for Ruff formatting and `uvx ruff check` for linting. Preserve existing Ruff
  config; without one, use Ruff's stable defaults instead of broad or preview rule sets.
- Apply Ruff safe fixes before formatting; review unsafe fixes and dead-code deletions against intended behavior.
- Use `uv check --locked` to run `ty` (or `uv check --script <file>` for PEP 723 scripts). Keep exactly one type
  checker—preserve `mypy`, Pyright, or `basedpyright` when declared.
- Avoid blanket `noqa`, `type: ignore`, exclusions, or generated baselines. Use narrow suppressions and explain
  non-obvious exceptions.

## Validation

- Add or update focused behavioral tests when the change warrants them.
- Run checks proportionate to the change plus required repository gates. Prefer project-owned/CI commands; otherwise
  pick relevant checks from:
  - `uv run --with pytest pytest`
  - `uvx ruff check .`
  - `uv format --check`
  - `uv check --locked`
- Report exactly which checks ran and any failures or unavailable checks.

## Specialized Checks

Run these only when the repository requires them or the task explicitly asks:

- **Branch coverage:** explicit test-gap or control-flow analysis.
- **Vulture:** dead-code investigations; treat findings as candidates and check dynamic use, decorators, registries,
  reflection, and entry points before deleting.
- **`deptry` / `uv audit --locked` / profiler:** dependency-declaration drift, security/release audits, or measured
  performance work.

## Configuration

- Prefer `pyproject.toml` unless the repository already uses dedicated tool config files.
- Keep tool configuration focused on project decisions; do not dump broad default rule sets into the repository.
