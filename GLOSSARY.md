# HomeLab

A bedroom/home office that runs itself from owned hardware, driven by voice and exposed to Claude as tools.

## Language

**Hub**:
The always-on Ubuntu laptop that runs the whole stack.
_Avoid_: server, box, Pi

**Service**:
The single Python process that holds the Gateway, camera pipeline and scheduled jobs.
_Avoid_: Python service, backend, app

**Gateway**:
The Service's MCP surface: its own tools plus the proxied Home Assistant tools, and the Claude app's one connector.
_Avoid_: MCP server, connector (when meaning the server side)
