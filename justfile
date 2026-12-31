# Same gate locally and in CI (.github/workflows/ci.yml runs `just gate`).

set shell := ["bash", "-euo", "pipefail", "-c"]

svc := "service"
# Python outside service/, relative to it; linted with its config (pyright: `include` in its pyproject)
py_extra := "../installer ../scripts/go-live/fake-hub"

default:
    @just --list

# venv + git hooks; the Claude Code SessionStart hook runs this
setup:
    cd {{svc}} && uv sync
    lefthook install

# auto-fix: mutates the tree, run before `gate`
tidy:
    cd {{svc}} && uv run ruff format . {{py_extra}}
    cd {{svc}} && uv run ruff check --fix . {{py_extra}}

# read-only verify
gate: lint typecheck lock test shellcheck script-test ci-config secrets audit

lint:
    cd {{svc}} && uv run ruff check . {{py_extra}}
    cd {{svc}} && uv run ruff format --check . {{py_extra}}

typecheck:
    cd {{svc}} && uv run pyright

lock:
    cd {{svc}} && uv lock --check

test:
    cd {{svc}} && uv run pytest

# rewrite tool schema goldens after an intended schema change; review the diff
regen-goldens:
    cd {{svc}} && REGENERATE_GOLDENS=1 uv run pytest -q tests/test_tool_goldens.py

# compose stack over HTTP (Docker if present, else podman); CI runs it too
smoke:
    scripts/smoke.sh

# deploy now instead of waiting for the Hub's 5 min timer: pull, compose up, sync HA scripts; sudo prompts
deploy:
    ssh -t hub 'sudo systemctl start homelab-deploy.service || { sudo journalctl -u homelab-deploy --no-pager -n 30; exit 1; }'

# real HA behind the Gateway (onboarding, new script -> tool, HA restart); local only, pulls HA
smoke-ha:
    scripts/smoke-ha.sh

# every tracked or untracked scripts/**/*.sh, tests/**/*.sh, installer/*.sh and the fake helpers; no-op when none
shellcheck:
    git ls-files -z --cached --others --exclude-standard 'scripts/*.sh' 'tests/*.sh' 'installer/*.sh' 'scripts/secrets/fake/*' 'scripts/go-live/fake-hub/bin/*' 'scripts/go-live/fake-mac/*' | xargs -0 -r shellcheck

# go-live wizard end to end against podman stand-ins (fake Hub over SSH, fake bws/gh); ~2 min, local only
go-live-dry-run:
    scripts/go-live/dry-run.sh --check

# every scripts/**/*.test.sh and fast tests/**/*-test.sh, e.g. the Dependabot automerge dry run
script-test:
    git ls-files -z --cached --others --exclude-standard 'scripts/*.test.sh' 'tests/*-test.sh' | xargs -0 -r -n1 bash

# hub-setup.sh twice in an Ubuntu systemd container (real apt, Docker, Tailscale); several min, CI runs it too
hub-bootstrap-test:
    tests/hub-bootstrap/run.sh

# schema-check Dependabot config and workflows
ci-config:
    uvx check-jsonschema==0.40.0 --builtin-schema vendor.dependabot .github/dependabot.yml
    uvx check-jsonschema==0.40.0 --builtin-schema vendor.github-workflows .github/workflows/*.yml

# commit history (CI also runs a full-history job)
secrets:
    gitleaks git --no-banner --redact .

# non-blocking: reports CVEs, never fails the gate
audit:
    -cd {{svc}} && uv export --frozen --format requirements-txt --no-emit-project -q | uvx pip-audit==2.10.1 --disable-pip --require-hashes -r /dev/stdin
