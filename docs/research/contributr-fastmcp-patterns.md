# FastMCP patterns to copy from contributr

Source: `~/Projects/contributr/backend`, fastmcp 4.1.3 (`pyproject.toml:40`).

## Copy

- A factory, `build_server(deps)`, at `app/agent_artefacts/api/mcp/server.py:180`. Each tool gets its own module. Dependencies are injected with `fastmcp.dependencies.Depends`.
- Tools are async functions with typed args and Pydantic return types. The docstring becomes the tool description.
- Every tool gets `ToolAnnotations` from shared presets: read, create, update and set. Read-only tools carry `read_only_hint`, so clients can auto-approve them.
- Constructor options: `mask_error_details=True` and `on_duplicate="error"`.
- Middleware:
  - a CallLog that writes one JSON line per tool call
  - a domain-error to ToolError mapper
  - `ResponseLimitingMiddleware`
- Transport is streamable HTTP with `stateless_http=True`. Our server runs it as its own uvicorn container, with no FastAPI wrapper.
- `server.mount()` composes sub-servers, here calendar, camera and reminders. `ProxyClient(StreamableHttpTransport(...))` re-exposes third-party MCPs such as the Home Assistant one.
- Tests:
  - Use an in-process client, `async with Client(server) as c: await c.call_tool(...)`.
  - Fake the adapters.
  - Set `fastmcp.settings.test_mode = True`.
  - Keep golden snapshots of the tool schemas. Examples: `tests/test_mcp_server.py` and `tests/mcp_support.py`.
- Dockerfile: `python:3.13-slim`, uv with `--locked`, a cache mount and compose healthchecks. It works under both podman and docker.

## Skip

- Entra `AzureProvider` OAuth, Redis token storage and the JWT-bearer assertion hack. For a personal server, use a static bearer token on the tailnet. Use FastMCP's GitHub or Google OAuth proxy, with a file store, only if the Claude or ChatGPT apps need remote access.
