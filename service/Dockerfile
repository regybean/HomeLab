FROM python:3.13-slim

# The one uv pin: Dependabot (docker, /service) bumps it, CI reads it from here,
# pyproject.toml required-version is only a floor.
COPY --from=ghcr.io/astral-sh/uv:0.12.17 /uv /bin/uv

WORKDIR /app

# Copy, not hardlink: the cache is a mount, gone after the step.
ENV UV_PYTHON_DOWNLOADS=never \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    PYTHONUNBUFFERED=1

COPY pyproject.toml uv.lock .python-version ./
RUN --mount=type=cache,id=homelab-uv,target=/root/.cache/uv uv sync --locked --no-dev

COPY homelab/ ./homelab/

RUN useradd --uid 10001 --user-group --no-create-home --shell /usr/sbin/nologin homelab
USER 10001

ENV PATH="/app/.venv/bin:$PATH"
EXPOSE 8000
CMD ["python", "-m", "homelab"]
