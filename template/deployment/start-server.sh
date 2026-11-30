#!/usr/bin/env sh
set -eu

: "${ASGI_APP:?Set ASGI_APP to the application ASGI callable (e.g. my_app.asgi:application)}"
exec gunicorn "${ASGI_APP}" --worker-class uvicorn_worker.UvicornWorker \
    --bind 0.0.0.0:8080 --workers "${WEB_CONCURRENCY:-4}" --access-logfile - --error-logfile -
