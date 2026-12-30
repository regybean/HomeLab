from fastmcp import FastMCP


def domain(name: str):
    """A sub-server for one domain. Masking and duplicate checks are per server, so each needs its own."""
    return FastMCP(name, mask_error_details=True, on_duplicate="error")
