FROM ghcr.io/astral-sh/uv:python3.13-bookworm-slim

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/app/.venv/bin:$PATH"

WORKDIR /opt/app
COPY . .
RUN uv sync --locked --no-dev \
    && useradd --uid 1000 --create-home --shell /usr/sbin/nologin app \
    && chown -R app:app /opt/app \
    && chmod 755 deployment/start-server.sh

USER app
EXPOSE 8080
STOPSIGNAL SIGTERM
CMD ["./deployment/start-server.sh"]
