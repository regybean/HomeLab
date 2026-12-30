# Corporate Mac stays off the tailnet

The dev Mac is Intune-managed corporate hardware and no Accenture device or data may join the homelab. So the Mac never runs Tailscale: Claude Code reaches the Gateway through the public Funnel URL with its own `cc` token, SSH to the Hub goes over the home LAN, and the Tailscale SSH Console in a browser covers access from away. For the same reason the F0.2 spike runs on the Hub, not the Mac.
