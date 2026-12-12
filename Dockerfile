FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    NODE_ENV=production \
    FLASK_DEBUG=0 \
    PORT=7860 \
    ML_API_URL=http://127.0.0.1:5000 \
    DB_SSL_CA=/etc/ssl/certs/ca-certificates.crt \
    SESSION_COOKIE_SECURE=1

# Install system dependencies, Nginx, CA certificates (for TiDB TLS), and Node.js 20 LTS
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gettext-base \
    gnupg \
    nginx \
    && curl -fsSL https://deb.nodesource.com/setup_20.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Hugging Face Spaces runs containers as UID 1000 (non-root)
RUN useradd -m -u 1000 user

WORKDIR /app

# 1. Install Python dependencies (web-flask)
COPY web-flask/requirements.txt /app/web-flask/requirements.txt
RUN pip install --no-cache-dir -r /app/web-flask/requirements.txt

# 2. Install Node.js production dependencies (backend)
COPY backend/package.json backend/package-lock.json /app/backend/
RUN cd /app/backend && npm ci --omit=dev

# 3. Copy application source & container scripts
COPY web-flask /app/web-flask
COPY backend /app/backend
COPY docker /app/docker

# Ensure LF line endings (safe when built from Windows) & non-root write permissions
RUN sed -i 's/\r$//' /app/docker/start.sh \
    && chmod +x /app/docker/start.sh \
    && mkdir -p /app/backend/uploads/avatars /app/web-flask/instance \
    && chown -R 1000:1000 /app

USER user

EXPOSE 7860

CMD ["/app/docker/start.sh"]
