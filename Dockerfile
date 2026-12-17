# ---- Stage 1: build the dependencies into a virtualenv ----
FROM python:3.12-slim AS builder
WORKDIR /build
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# ---- Stage 2: small runtime image, non-root user ----
FROM python:3.12-slim
ARG APP_VERSION=1.0.0
LABEL org.opencontainers.image.title="task-api" \
      org.opencontainers.image.authors="Mohamed Bouchehda" \
      org.opencontainers.image.source="https://github.com/BOUCHEHDAmohamed/devops-task-api"
ENV PATH="/opt/venv/bin:$PATH" \
    APP_VERSION=$APP_VERSION \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
# Patch OS packages (Trivy found fixable HIGH CVEs in the Debian base layer)
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 appuser
WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY app/ ./app/
USER 10001
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')" || exit 1
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
