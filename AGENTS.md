# HomeLab

A bedroom/home office that runs itself from owned hardware, driven by voice from the phone, with everything exposed to Claude as tools. Public repo: never commit secrets (they live in Bitwarden Secrets Manager).

## Navigation

- `service/`: the **Service** (uv project, Python 3.13, FastMCP). Package `homelab/`, tests `tests/`, `Dockerfile`.
- `scripts/`: Hub shell scripts (bash strict mode, shellcheck-clean). `scripts/ci/`: CI helpers; `*.test.sh` run by `just script-test`.
- `.github/`: CI (`workflows/ci.yml`: gate, history scan, GHCR publish on main, Dependabot automerge) and `dependabot.yml`.
- `GLOSSARY.md`: domain terms (Hub, Service, Gateway). Use them.
- `docs/adr/`: decisions. `docs/plan/features.md`: feature plan. `docs/research/`: background, incl. `contributr-fastmcp-patterns.md`.
- `docs/agents/`: agent how-tos. Start with [quality-gate.md](docs/agents/quality-gate.md).

## Commands (repo root, via `just`)

- `just setup`: `uv sync` + `lefthook install` (runs on Claude Code session start).
- `just tidy`: ruff format + ruff check --fix. Mutates the tree.
- `just gate`: read-only verify. Same command CI runs.
- Single steps: `just lint`, `just typecheck`, `just test`, `just lock`, `just shellcheck`, `just script-test`, `just ci-config`, `just secrets`, `just audit`.

## What must pass

`just gate` green before any commit you hand off: ruff check, ruff format check, pyright (basic), `uv lock --check`, pytest, shellcheck on `scripts/**/*.sh`, `scripts/**/*.test.sh`, schema check of Dependabot + workflows, gitleaks. pip-audit runs but never blocks.

The pre-commit hook (lefthook) only formats, lint-fixes staged Python and scans staged changes for secrets. Commits tidy; the gate verifies.

## Pins

uv `0.12.17` moves together in `service/pyproject.toml` (`required-version`), `service/Dockerfile` and `.github/workflows/ci.yml`. ruff is pinned exactly in `service/pyproject.toml`.
