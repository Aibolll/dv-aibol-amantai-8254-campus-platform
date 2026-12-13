# syntax=docker/dockerfile:1
# dv-aibol-amantai-8254 — Career Fair Booths API image.
# Multi-stage: dependencies are built in "build", the runtime stage gets only the venv + app code.
# No secrets are passed at build time (no ARG/ENV with passwords); they arrive at runtime as files
# (*_FILE env vars pointing to a mounted Kubernetes Secret).

# --- build stage: install dependencies into a virtualenv ---
FROM python:3.12-slim AS build
WORKDIR /build
RUN python -m venv /venv
COPY requirements.txt .
RUN /venv/bin/pip install --no-cache-dir -r requirements.txt

# --- runtime stage: only the venv + the app, running as non-root ---
FROM python:3.12-slim
ARG APP_VERSION=dev
ARG GIT_SHA=unknown
LABEL org.opencontainers.image.title="dv-aibol-amantai-8254-app" \
      org.opencontainers.image.description="Career Fair Booths API (CSS4003 final project)" \
      org.opencontainers.image.version="${APP_VERSION}" \
      org.opencontainers.image.revision="${GIT_SHA}" \
      org.opencontainers.image.source="https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform"
# pick up Debian security fixes newer than the base image (keeps Trivy green)
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*
ENV PATH="/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION=${APP_VERSION} \
    GIT_SHA=${GIT_SHA}
RUN groupadd --gid 10001 app && useradd --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin app
WORKDIR /app
COPY --from=build /venv /venv
COPY app ./app
RUN mkdir -p /app/data/uploads && chown -R 10001:10001 /app/data
# numeric UID:GID so Kubernetes can enforce runAsNonRoot
USER 10001:10001
EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=3s --start-period=20s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)" || exit 1
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--timeout-graceful-shutdown", "10"]
