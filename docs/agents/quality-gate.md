# Quality gate

One gate, run the same way locally and in CI: `just gate` (see `justfile`).

## As you go

Run the step you touched, e.g. `just test` or `just typecheck`. For a single test: `cd service && uv run pytest tests/test_system.py`.

## At the end

```bash
just tidy   # auto-fix: ruff format + ruff check --fix
just gate   # read-only: lint, typecheck, lock, test, shellcheck, script-test, ci-config, secrets, audit
```

The gate never fixes, so run `tidy` first. `audit` (pip-audit) reports but never fails.

## CI

`.github/workflows/ci.yml` runs `just gate` on PRs and pushes to `main`, plus a full-history gitleaks job, `just smoke` and `just hub-bootstrap-test` (rootful podman). In-progress runs are cancelled except on `main`.

On `main` (push or dispatch), `publish` builds the amd64 image and pushes `ghcr.io/regybean/homelab-service:main` and `:<sha>` (private package). PRs never push.

Dependabot (`.github/dependabot.yml`: docker-compose, uv, docker on `service/Dockerfile` (uv image, python patch), github-actions) PRs automerge via the `automerge` job once gate + history scan pass, then it dispatches CI on `main` so the image is rebuilt (GITHUB_TOKEN merges don't fire `push`). HA image bumps are skipped by `scripts/ci/automerge-allowed.sh` and need a manual merge. Repo settings (secret scanning, push protection, allow auto-merge): `scripts/github-repo-settings.sh`.

## Hooks

lefthook pre-commit (`lefthook.yml`): ruff format and `ruff check --fix` on staged `service/**/*.py`, gitleaks on staged changes. A staged secret blocks the commit. Allowlisted: `*.example` (`.gitleaks.toml`).
