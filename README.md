# Task API: a DevOps end-to-end project

![CI/CD](https://github.com/BOUCHEHDAmohamed/devops-task-api/actions/workflows/ci-cd.yml/badge.svg)
![CodeQL](https://github.com/BOUCHEHDAmohamed/devops-task-api/actions/workflows/codeql.yml/badge.svg)

**Author:** Mohamed Bouchehda

A small REST API for managing tasks (to-do items), built to practise the full DevOps cycle:
code → tests → container → CI/CD → security scans → Kubernetes → observability.

| Area | Tools |
|---|---|
| Backend | Python 3.12, FastAPI (`app/main.py`, under 150 lines) |
| Tests | pytest (12 tests) |
| Container | Docker (multi-stage, non-root), Docker Compose |
| CI/CD | GitHub Actions |
| Registry | GitHub Container Registry (ghcr.io) |
| SAST | Bandit, Semgrep, CodeQL; Trivy for the image |
| DAST | OWASP ZAP API scan against the API running in Kubernetes |
| Kubernetes | kind (in CI) / minikube (locally) |
| Observability | Prometheus metrics, Grafana dashboard, JSON logs, OpenTelemetry tracing → Jaeger |

---

## 1. API reference

| Method | Path | Description | Success code |
|---|---|---|---|
| GET | `/health` | Liveness/readiness check | 200 |
| GET | `/metrics` | Prometheus metrics | 200 |
| GET | `/tasks` | List all tasks | 200 |
| POST | `/tasks` | Create a task `{"title": "...", "done": false}` | 201 |
| GET | `/tasks/{id}` | Get one task | 200 / 404 |
| PUT | `/tasks/{id}` | Replace a task | 200 / 404 |
| DELETE | `/tasks/{id}` | Delete a task | 204 / 404 |

Interactive docs (Swagger UI) are at **http://localhost:8000/docs** and the OpenAPI spec is at `/openapi.json`.

### Examples (curl)

```bash
# Create
curl -X POST http://localhost:8000/tasks -H "Content-Type: application/json" -d '{"title": "Write Dockerfile"}'
# -> {"title":"Write Dockerfile","done":false,"id":1}

# List
curl http://localhost:8000/tasks

# Update
curl -X PUT http://localhost:8000/tasks/1 -H "Content-Type: application/json" -d '{"title": "Write Dockerfile", "done": true}'

# Delete
curl -X DELETE http://localhost:8000/tasks/1 -i      # -> HTTP/1.1 204 No Content

# Error case
curl http://localhost:8000/tasks/42                  # -> {"detail":"Task not found"} (404)
```

On Windows PowerShell, use `curl.exe` instead of `curl`, or:

```powershell
Invoke-RestMethod -Method Post -Uri http://localhost:8000/tasks -ContentType "application/json" -Body '{"title":"Write Dockerfile"}'
```

---

## 2. Run locally (without Docker)

Requirements: Python 3.12+.

```bash
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements-dev.txt

uvicorn app.main:app --reload --port 8000   # start the API
pytest -v                                   # run the tests
ruff check app tests                        # lint
bandit -r app                               # SAST locally
```

---

## 3. Docker

```bash
# Build and run the API alone
docker build -t task-api:local .
docker run --rm -p 8000:8000 task-api:local

# Pull the published image
docker pull ghcr.io/bouchehdamohamed/task-api:latest
docker run --rm -p 8000:8000 ghcr.io/bouchehdamohamed/task-api:latest
```

### Full stack with Docker Compose (API + Prometheus + Grafana + Jaeger)

```bash
docker compose up --build -d
./scripts/generate-traffic.sh            # Windows: .\scripts\generate-traffic.ps1
```

| Service | URL |
|---|---|
| API / Swagger | http://localhost:8000/docs |
| Prometheus | http://localhost:9090 |
| Grafana dashboard "Task API" | http://localhost:3000 (anonymous viewer; admin login: admin/admin) |
| Jaeger (traces) | http://localhost:16686 |

Stop: `docker compose down`.

---

## 4. Kubernetes (minikube)

```bash
minikube start
# Option A: use the published image
kubectl apply -k k8s/
kubectl -n task-api set image deployment/task-api task-api=ghcr.io/bouchehdamohamed/task-api:latest

# Option B: use a locally built image
minikube image build -t task-api:local .
kubectl apply -k k8s/
kubectl -n task-api set image deployment/task-api task-api=task-api:local

kubectl -n task-api rollout status deployment/task-api
kubectl -n task-api get pods,svc,hpa
```

Access the services:

```bash
minikube service task-api -n task-api --url                 # API (NodePort 30080)
kubectl -n task-api port-forward svc/task-api 8080:80        # or: http://localhost:8080
kubectl -n task-api port-forward svc/prometheus 9090:9090    # Prometheus
kubectl -n task-api port-forward svc/jaeger 16686:16686      # Jaeger UI
kubectl -n task-api logs -l app=task-api -f                  # structured logs
```

What is deployed (`k8s/`): Namespace, ConfigMap, Deployment (2 replicas, rolling update,
readiness/liveness probes, CPU/memory limits, non-root and read-only filesystem),
NodePort Service, HorizontalPodAutoscaler (2–5 pods), Prometheus and Jaeger.

With **kind** instead of minikube: `kind create cluster`, `kind load docker-image task-api:local`, then the same `kubectl` commands.

---

## 5. CI/CD pipeline

`.github/workflows/ci-cd.yml` runs on every pull request and every push to `main`:

```
 test ──┐
        ├──> build image ──> deploy to kind ──> smoke test ──> DAST (ZAP) ──> push to GHCR (ghcr.io)
 sast ──┘     + Trivy scan                                                   (main branch only)
```

1. **Lint & tests**: ruff, pytest, and a check that `app/main.py` stays under 150 lines.
2. **SAST**: Bandit (fails on medium/high findings) and Semgrep (`p/python`, `p/owasp-top-ten`). Results go to the GitHub Security tab.
3. **Build**: Docker image built once, scanned with Trivy, and reused by the next jobs.
4. **Deploy**: a kind cluster is created inside the runner; the manifests are applied and the rollout is checked.
5. **Smoke test**: real HTTP calls against the deployed service.
6. **DAST**: OWASP ZAP scans every endpoint from `/openapi.json`. Reports are uploaded as an artifact.
7. **Push**: on `main`, the image is pushed to GitHub Container Registry (`ghcr.io/bouchehdamohamed/task-api`) as `:latest` and `:<short-sha>`.

`codeql.yml` also runs GitHub CodeQL weekly and on each PR, and Dependabot keeps dependencies up to date.

**No secrets needed**: the push uses the workflow's built-in `GITHUB_TOKEN` (`packages: write`).

---

## 6. Observability

- **Metrics** (`/metrics`): `http_requests_total{method,path,status}`, `http_request_duration_seconds` (histogram → p95 latency), `tasks_total`. The Grafana dashboard shows request rate, p95 latency, error rate and the number of tasks.
- **Logs**: one JSON line per request (method, path, status, duration) and per error, each with its `trace_id`:
  ```json
  {"ts": "2026-12-17T13:38:49.911Z", "level": "INFO", "service": "task-api", "msg": "request", "trace_id": "86d575e59d5f52b3799f53ea0ffeaebd", "method": "POST", "path": "/tasks", "status": 201, "duration_ms": 2.09}
  ```
- **Tracing**: OpenTelemetry creates a span for every request, plus child spans for store operations (`store.create`, …). Spans are sent over OTLP to Jaeger. Each response carries an `X-Trace-Id` header, so a log line, a response and a trace can be matched.

---

## 7. Project structure

```
app/main.py                 REST API + metrics + logs + tracing
tests/test_api.py           unit tests
Dockerfile, .dockerignore   container image
docker-compose.yml          local stack (API, Prometheus, Grafana, Jaeger)
k8s/                        Kubernetes manifests (kustomize)
observability/              Prometheus config, Grafana datasource + dashboard
.github/workflows/          CI/CD and CodeQL pipelines
.github/                    PR + issue templates, Dependabot
scripts/                    GitHub setup, traffic generator
docs/                       report, step-by-step guide, peer review guide, evidence
```

See [`docs/GUIDE.md`](docs/GUIDE.md) for the step-by-step plan (issues, branches, PRs) and
[`docs/REPORT.md`](docs/REPORT.md) for the final report.
