"""Every tool takes one of these presets. Clients may auto-approve READ tools."""

from mcp.types import ToolAnnotations

READ = ToolAnnotations(read_only_hint=True, idempotent_hint=True)
CREATE = ToolAnnotations(read_only_hint=False, destructive_hint=False, idempotent_hint=False)
UPDATE = ToolAnnotations(read_only_hint=False, destructive_hint=True, idempotent_hint=False)
SET = ToolAnnotations(read_only_hint=False, destructive_hint=False, idempotent_hint=True)
