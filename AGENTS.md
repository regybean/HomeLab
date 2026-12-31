# HomeLab

A bedroom/home office that runs itself from owned hardware, driven by voice from the phone, with everything exposed to Claude as tools. Public repo: never commit secrets (they live in Bitwarden Secrets Manager).

## Go-live

Wiped laptop to live Hub: `scripts/go-live.sh` from the Mac, repo root. Resumable wizard; it stops only for steps the human must do. Progress in `.go-live/` (gitignored); `--status`, `--redo ID`. After go-live, `.env.local` holds `GATEWAY_URL` and `GATEWAY_CC_TOKEN` for checks from the Mac.

## Navigation

- `service/`: the **Service** (uv project, Python 3.13, FastMCP). Package `homelab/`, tests `tests/`, `Dockerfile`.
- `compose.yaml`: the Hub's stack (HA Container on host network, Mosquitto, the Service). `compose.smoke.yaml` builds the Service locally for `just smoke`. `compose.smoke-ha.yaml` gives `just smoke-ha` a throwaway HA config.
- `ha/config/`: HA config bind-mounted into HA. Only YAML is tracked (`configuration.yaml`, `automations.yaml`, `scripts.yaml`, `packages/` one file per feature); runtime state, DB, logs and `backups/` are gitignored. Secrets via `!env_var`.
- `mosquitto/`: broker config.
- `scripts/`: Hub shell scripts (bash strict mode, shellcheck-clean). `scripts/ci/`: CI helpers; `*.test.sh` run by `just script-test`.
- `scripts/secrets/`: `seed.sh` creates every `.env.example` key in Bitwarden Secrets Manager (`rotate KEY` replaces one); `qr.sh KEY` shows one as a terminal QR. bws/qrencode run in podman (`Containerfile`).
- `.env.example`: every secret key, one comment each. New secret: add it here, to `compose.yaml` (`${VAR:?}`), `scripts/smoke.sh` exports, and `scripts/secrets/seed.sh`.
- `.github/`: CI (`workflows/ci.yml`: gate, history scan, GHCR publish on main, Dependabot automerge) and `dependabot.yml`.
- `GLOSSARY.md`: domain terms (Hub, Service, Gateway). Use them.
- `docs/adr/`: decisions. `docs/plan/features.md`: feature plan. `docs/research/`: background, incl. `contributr-fastmcp-patterns.md`.
- `docs/agents/`: agent how-tos. Start with [quality-gate.md](docs/agents/quality-gate.md).

## Commands (repo root, via `just`)

- `just setup`: `uv sync` + `lefthook install` (runs on Claude Code session start).
- `just tidy`: ruff format + ruff check --fix. Mutates the tree.
- `just gate`: read-only verify. Same command CI runs.
- `just deploy`: run the Hub's deploy now over `ssh hub` (sudo prompts) instead of waiting for its 5 min timer: `git pull`, compose pull + up, HA `sync-scripts`. Push first; the Hub pulls `main`.
- `just smoke`: compose stack over HTTP (Docker if present, else podman; `COMPOSE=` overrides). Not part of `gate`; CI runs it as its own job.
- `just hub-bootstrap-test`: `scripts/hub-setup.sh` twice in an Ubuntu systemd container (podman; `PODMAN=` overrides), second run must change nothing. Several minutes; CI runs it as its own job.
- `just smoke-ha`: real HA in compose, onboarded headlessly, behind the Gateway. Local only, because it pulls the HA image.
- Single steps: `just lint`, `just typecheck`, `just test`, `just lock`, `just shellcheck`, `just script-test`, `just ci-config`, `just secrets`, `just audit`.
- `just update-tool-schemas`: each tool's schema, as clients see it, is committed in `service/tests/tool_schemas/<tool>.json` and `just test` fails when one drifts. After an intended tool change, run this to rewrite the files, then review the git diff.

## Adding a tool

Full steps, including the no-code HA script path: [docs/agents/adding-tools.md](docs/agents/adding-tools.md).

- HA script: add it to `ha/config/`. The Gateway proxies HA's `/api/mcp` unprefixed (`service/homelab/ha.py`), and every deploy tick runs `homelab.ha_setup sync-scripts` (on the Hub: `bws run -- scripts/ha-setup.sh ARGS`).
- Own module per domain in `service/homelab/`, exposing `build(deps) -> FastMCP` made with `domain(name)`. Register it in `DOMAINS` (`server.py`); its tools are exposed as `<namespace>_<tool>`.
- Async function, typed args, Pydantic return, docstring = description, one preset from `annotations.py` (`READ` for read-only).
- Caller-facing failures: raise a `DomainError` subclass. Anything else is masked.
- New outside dependency: add a field to `Deps` (`deps.py`), built in `Deps.from_settings`.
- Test with in-process `Client(build_server(make_deps()))` (`tests/support.py`), then `just update-tool-schemas`.

## Testing

No fake services: no stub `bws`/`gh`/`ssh`/`systemctl`, no stand-in HA. Test our own code in process (pytest), and anything outside it against the real thing in a container: the Service over HTTP (`just smoke`), real HA (`just smoke-ha`), real Ubuntu systemd (`just hub-bootstrap-test`), the real ISO (`installer/test.sh`). What can't run for real (Bitwarden, GitHub, the Hub hardware, the go-live wizard) is shellchecked and checked by hand at go-live.

## What must pass

`just gate` green before any commit you hand off: ruff check, ruff format check, pyright (basic) on `service/` and `installer/*.py`, `uv lock --check`, pytest, shellcheck on `scripts/**/*.sh`, `scripts/**/*.test.sh` and `tests/**/*-test.sh`, schema check of Dependabot + workflows, gitleaks. pip-audit runs but never blocks.

The pre-commit hook (lefthook) only formats, lint-fixes staged Python and scans staged changes for secrets. Commits tidy; the gate verifies.

## Pins

uv is pinned once, in `service/Dockerfile` (`ghcr.io/astral-sh/uv:X`): Dependabot bumps it, CI reads it from there, `service/pyproject.toml` `required-version` is only a floor. ruff is pinned exactly in `service/pyproject.toml`.
