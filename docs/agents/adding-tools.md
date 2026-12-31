# Adding a tool

There are two ways to add a tool to the Gateway. Use an HA script when HA can already do the job. Write a Python tool when the job needs code HA doesn't have, such as a camera pipeline or an outside API.

## HA script (no Gateway change)

The Gateway proxies HA's full `/api/mcp` (ADR 0001) without caching, so HA's tools appear unprefixed under their HA names, for example `intent__HassTurnOn` or `script__desk_on`.

1. Add the script to `ha/config/scripts.yaml`, or to `ha/config/packages/<feature>.yaml` if it belongs to a feature. Give it an `alias` and a `description`, because the description becomes the tool's description. Declare `fields` for arguments.
2. Commit and push. Every Hub deploy tick (5 min) runs `python -m homelab.ha_setup sync-scripts`, so scripts made in the HA UI become tools too. That command reloads scripts and exposes every script to Assist. HA lists a script as its own MCP tool only after it is exposed, and scripts aren't exposed by default.
3. The tool shows up as `script__<id>` on the next tool list. You don't need to rebuild or restart the Service.

Until a script is exposed, Claude can still run it through `homeassistant__call_action`, and `script__list_scripts` lists it.

Testing:
- Locally, `just smoke-ha` runs the same flow end to end against real HA in podman.
- On the Hub, a failed deploy tick retries sync-scripts on the next one.

Proxied names must not clash with the Gateway's own tools (`<domain>_<tool>`). Own tools clashing with each other stop the Service at startup. An HA tool with an own tool's name is hidden (the own tool wins) and every tool list logs `{"event": "ha_tool_collision", "tools": [...]}`: rename the HA script.

## Python tool (code, test, schema file)

1. Create a module per domain, `service/homelab/<domain>.py`, with `build(deps) -> FastMCP` made through `domain("<domain>")`. Register it in `DOMAINS` in `server.py`. Its tools are exposed as `<domain>_<tool>`.
2. Write each tool as an async function with typed args, a Pydantic return type and a docstring, which becomes the description. Pick one preset from `annotations.py` (`READ`, `CREATE`, `UPDATE` or `SET`).
3. For a failure the caller should see, raise a `DomainError` subclass. Every other error is masked.
4. Put any new outside dependency in a field on `Deps` (`deps.py`) and build it in `Deps.from_settings`. Don't fake it in tests: check it against the real thing in a container, the way `just smoke-ha` does for HA.
5. Test in process with `Client(build_server(make_deps()))` from `tests/support.py`. See `tests/test_system.py`.
6. Run `just update-tool-schemas`. It writes the tool's schema, as clients see it, to `service/tests/tool_schemas/<name>.json`. Review and commit it; `just test` fails whenever a schema drifts from its file.
7. Run `just tidy && just gate`.
