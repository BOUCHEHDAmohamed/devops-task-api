# DevOps Project: Final Report

**Student:** Mohamed Bouchehda  **Project:** Task API, a REST service delivered end to end with DevOps practices
**Repository:** https://github.com/BOUCHEHDAmohamed/devops-task-api  **Image:** `ghcr.io/bouchehdamohamed/task-api`

## 1. Architecture

```
 Developer ──PR──> GitHub ──> GitHub Actions: test · SAST · build+Trivy · deploy to kind · DAST · push
                                                                                         │
                                                                          ghcr.io image (GHCR)
                                                                                         │
                     ┌──────────────────── Kubernetes (minikube / kind), namespace task-api ──────────────────┐
 client ──HTTP──>    │ NodePort Service ──> Deployment task-api (2–5 pods, HPA) ──OTLP──> Jaeger (traces)      │
                     │                                   ▲ /metrics scraped by Prometheus ──> Grafana          │
                     │                                   └ JSON logs on stdout ──> kubectl logs                │
                     └─────────────────────────────────────────────────────────────────────────────────────────┘
```

The service is a FastAPI application (`app/main.py`, 148 lines) exposing CRUD endpoints on `/tasks`,
plus `/health` and `/metrics`. Data is kept in memory behind a lock: the focus of the project is the
delivery pipeline, not persistence. Validation uses Pydantic models, and the OpenAPI spec is generated
automatically, which the DAST scan reuses.

## 2. Tools and workflow

| Stage | Tool | Choice rationale |
|---|---|---|
| Planning | GitHub Issues, Project board, milestone | 10 issues, one per task, with labels |
| Version control | Git, GitHub, one branch + PR per issue, squash merge | small, reviewable changes; peer review on PRs |
| Code / tests | Python 3.12, FastAPI, pytest (12 tests), ruff | fast to write, automatic docs |
| Container | Multi-stage Dockerfile, non-root, healthcheck; Docker Compose | image ≈ slim base, no build tools |
| CI/CD | GitHub Actions | integrated with PRs, free runners |
| Registry | GitHub Container Registry (`:latest` + `:<sha>` tags) | no extra account; the sha tag makes each deployment traceable |
| Orchestration | Kubernetes with kind (CI) and minikube (local) | same manifests in both |

The pipeline runs on every PR and push to `main`: **lint + tests** (and a check that the backend stays
under 150 lines) and **SAST** run in parallel. If both pass, the image is **built once**, scanned by
**Trivy**, saved as an artifact, then **deployed to a kind cluster** created inside the runner. A **smoke test**
calls the real endpoints and **OWASP ZAP** scans the running API. Only on `main`, and only if all of this
passes, is the image **pushed to GitHub Container Registry**. Building once and promoting the same image guarantees that what
was tested is what gets published.

## 3. Observability

- **Metrics:** `http_requests_total{method,path,status}` (counter), `http_request_duration_seconds`
  (histogram, used for p95 latency) and `tasks_total` (gauge). Route templates (`/tasks/{task_id}`) are used as
  labels to avoid one time series per id. Prometheus scrapes every 5 s; a provisioned Grafana dashboard shows
  request rate, p95 latency, 4xx/5xx rate and stored tasks.
- **Logs:** a custom JSON formatter writes one line per request (method, path, status, duration_ms) and per
  error/warning, to stdout as recommended for containers.
- **Tracing:** OpenTelemetry auto-instruments FastAPI and adds manual child spans for store operations
  (`store.create`, `store.update`, `store.delete`), exported over OTLP/HTTP to Jaeger. The same `trace_id`
  appears in the log line and in the `X-Trace-Id` response header, which links the three signals together.

Evidence: `docs/evidence/` (dashboard, Prometheus query, Jaeger trace, sample logs and metrics).

## 4. Security

| Type | Tool | Result |
|---|---|---|
| SAST | Bandit (build fails on medium/high) | 0 issues (113 lines scanned) |
| SAST | Semgrep `p/python` + `p/owasp-top-ten` | <fill in from the CI artifact> |
| SAST | GitHub CodeQL | <fill in from the Security tab> |
| Image scan | Trivy (CRITICAL/HIGH, fixed only) | <fill in from trivy-report.txt> |
| DAST | OWASP ZAP API scan on the service deployed in kind | <e.g. 0 high, N low/informational alerts> |

Hardening: non-root UID 10001, read-only root filesystem, all Linux capabilities dropped,
`allowPrivilegeEscalation: false`, resource limits, input length validation, secrets only in GitHub Actions
secrets, Dependabot for dependency updates.

## 5. Kubernetes setup

Kustomize applies: Namespace `task-api`, a ConfigMap (service name, log level, OTLP endpoint), a Deployment
with 2 replicas, a rolling update with `maxUnavailable: 0` (zero-downtime), readiness and liveness probes on
`/health`, CPU/memory requests and limits, a NodePort Service (port 30080), an HPA (2–5 pods at 70 % CPU),
and in-cluster Prometheus and Jaeger. In CI the image is loaded into kind directly; locally, minikube pulls it
from ghcr.io (or uses a locally built image).

## 6. Lessons learned

- **Shift left pays off:** running SAST and tests on each PR catches problems before review, and ZAP on a real
  deployment finds things static tools cannot see (headers, error pages).
- **Build once, deploy everywhere:** passing the same image between jobs avoids "it worked in the test build".
- **Observability must be designed in:** without the shared trace id, logs, metrics and traces are three
  separate stories. Metric label cardinality is an easy mistake (raw paths vs. route templates).
- **Small PRs make reviews useful:** one issue per PR kept each review focused and fast.
- **Next steps:** persistent database (PostgreSQL + StatefulSet), Helm chart, GitOps with Argo CD, alerting
  rules in Prometheus, cloud deployment.

---

### Presentation plan (~10 min)

1. Problem and goal (1 min) → 2. Architecture diagram (1 min) → 3. Live demo: a PR, the pipeline graph, the
image on ghcr.io (2 min) → 4. `kubectl get all` + Swagger call through minikube (2 min) → 5. Grafana dashboard
and one Jaeger trace matched to a log line by its trace id (2 min) → 6. Security results (1 min) → 7. Lessons
learned (1 min). Keep screenshots as a backup in case the live demo fails.
