# Public Gateway proxies Home Assistant as admin

The Gateway proxies HA's full `/api/mcp` with an admin long-lived token, not the non-admin `/api/mcp/assist` device-control endpoint, so Claude can reach scripts, automations and config as well as exposed entities. The Gateway is public through Tailscale Funnel, so its bearer tokens are the only guard: a leaked token means full HA admin. Accepted for a single-user homelab; the mitigation is long random tokens that can be rotated in the secrets store.
