#!/usr/bin/env bash
set -euo pipefail

export PORT="${PORT:-7860}"

mkdir -p \
  /tmp/nginx_client_body \
  /tmp/nginx_proxy \
  /tmp/nginx_fastcgi \
  /tmp/nginx_uwsgi \
  /tmp/nginx_scgi \
  /app/backend/uploads/avatars \
  /app/web-flask/instance

envsubst '${PORT}' < /app/docker/nginx.conf.template > /tmp/nginx.conf

echo "[GlucoSafe] Starting Flask ML & Admin Portal on 127.0.0.1:5000..."
(
  cd /app/web-flask
  exec gunicorn "glucosafe:create_app()" \
    --bind 127.0.0.1:5000 \
    --workers 1 \
    --threads 2 \
    --timeout 120 \
    --access-logfile - \
    --error-logfile -
) &
FLASK_PID=$!

echo "[GlucoSafe] Starting Express Backend API on 127.0.0.1:3000..."
(
  cd /app/backend
  export PORT=3000
  export ML_API_URL="http://127.0.0.1:5000"
  exec node src/server.js
) &
NODE_PID=$!

echo "[GlucoSafe] Starting Nginx Reverse Proxy on 0.0.0.0:${PORT}..."
nginx -c /tmp/nginx.conf -g "daemon off;" &
NGINX_PID=$!

cleanup() {
  echo "[GlucoSafe] Shutting down services..."
  kill -TERM "$NGINX_PID" "$NODE_PID" "$FLASK_PID" 2>/dev/null || true
  wait "$NGINX_PID" "$NODE_PID" "$FLASK_PID" 2>/dev/null || true
}

trap cleanup SIGTERM SIGINT

# Exit immediately if any core process crashes so the platform restarts the container
wait -n "$FLASK_PID" "$NODE_PID" "$NGINX_PID"
EXIT_CODE=$?
echo "[GlucoSafe] A core process exited with code ${EXIT_CODE}. Stopping container..."
cleanup
exit "$EXIT_CODE"
