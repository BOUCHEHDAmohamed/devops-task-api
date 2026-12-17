# DevOps Project: Final Report

**Student:** Mohamed Bouchehda  **Project:** Task API, a REST service delivered end to end with DevOps practices
**Repository:** https://github.com/BOUCHEHDAmohamed/devops-task-api  **Image:** `ghcr.io/bouchehdamohamed/task-api`

## 1. Architecture

```
 Developer ──PR──> GitHub ──> GitHub Actions: test · SAST · build+Trivy · deploy to kind · DAST · push
                                                                                         │
                                                                            ghcr.io image
                                                                                         │
                     ┌──────────────────── Kubernetes (kind / Docker Desktop), namespace task-api ─────────────┐
 client ──HTTP──>    │ NodePort Service ──> Deployment task-api (2–5 pods, HPA) ──OTLP──> Jaeger (traces)      │
                     │                                   ▲ /metrics scraped by Prometheus ──> Grafana          │
                     │                                   └ JSON logs on stdout ──> kubectl logs                │
                     └─────────────────────────────────────────────────────────────────────────────────────────┘
```

The service is a FastAPI application (`app/main.py`, 149 lines) exposing CRUD endpoints on `/tasks`,
plus `/health` and `/metrics`. Data is kept in memory behind a lock: the focus of the project is the
delivery pipeline, not persistence. Validation uses Pydantic models, and the OpenAPI spec is generated
automatically, which the DAST scan reuses.

## 2. Tools and workflow

| Stage | Tool | Choice rationale |
|---|---|---|
| Planning | GitHub Issues, Project board, milestone | 10 issues, one per task, with labels |
| Version control | Git, GitHub, one branch + PR per issue, squash merge | small, reviewable changes; peer review on PRs |
| Code / tests | Python 3.12, FastAPI, pytest (13 tests), ruff | fast to write, automatic docs |
| Container | Multi-stage Dockerfile, non-root, healthcheck; Docker Compose | image ≈ slim base, no build tools |
| CI/CD | GitHub Actions | integrated with PRs, free runners |
| Registry | GitHub Container Registry (`:latest` + `:<sha>` tags) | no extra account; the sha tag makes each deployment traceable |
| Orchestration | Kubernetes with kind (CI) and Docker Desktop (local) | same manifests in both |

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

Evidence (`docs/evidence/`): Grafana dashboard with live data (`screenshots/04-grafana-dashboard.png`), Prometheus
query (`05`), a Jaeger trace with its child spans (`07`), the `/metrics` output (`metrics-endpoint.txt`) and JSON logs
from Docker Compose and Kubernetes (`compose-logs.txt`, `k8s-logs.txt`).

## 4. Security

The first full run on `main` reported, and a dedicated issue + pull request then fixed:

| Type | Tool | First run on `main` | After the fix PR |
|---|---|---|---|
| SAST | Bandit (build fails on medium/high) | 0 issues (113 lines) | 0 issues |
| SAST | Semgrep `p/python` + `p/owasp-top-ten` (564 rules) | 0 findings | 0 findings |
| SAST | GitHub CodeQL | 0 open alerts | 0 open alerts |
| Image scan | Trivy (HIGH/CRITICAL with a fix) | 11 HIGH, 0 CRITICAL (Debian base: glibc, openssl, zstd, shadow-utils); 0 in Python packages | **0** HIGH/CRITICAL (the build now fails on any fixable one) |
| DAST | OWASP ZAP API scan on the service deployed in kind | 0 high/medium, 2 low (missing `X-Content-Type-Options`, `Cross-Origin-Resource-Policy`), 3 informational | **0** high/medium/low, 3 informational only |

Fixes: `apt-get upgrade` in the runtime image, the two security headers on every response (+ a test), and Trivy
now **fails the build** on any fixable HIGH/CRITICAL vulnerability. The same PR moved every GitHub Action to its
current major version (Node.js 20 and CodeQL v3 deprecation warnings).

Hardening: non-root UID 10001, read-only root filesystem, all Linux capabilities dropped,
`allowPrivilegeEscalation: false`, resource limits, input length validation, Trivy action pinned to a commit SHA,
no long-lived secrets (the registry push uses the short-lived `GITHUB_TOKEN`), Dependabot for dependency updates.

## 5. Kubernetes setup

Kustomize applies: Namespace `task-api`, a ConfigMap (service name, log level, OTLP endpoint), a Deployment
with 2 replicas, a rolling update with `maxUnavailable: 0` (zero-downtime), readiness and liveness probes on
`/health`, CPU/memory requests and limits, a NodePort Service (port 30080), an HPA (2–5 pods at 70 % CPU),
and in-cluster Prometheus and Jaeger. The same manifests run in a **kind** cluster created inside each CI run
(image loaded with `kind load`) and in **Docker Desktop's Kubernetes** on my laptop, where the service answers at
`http://localhost:30080` (`k8s-get-all.txt`, `screenshots/02-swagger-kubernetes.png`).

## 6. Lessons learned

- **Shift left pays off:** running SAST and tests on each PR catches problems before review, and ZAP on a real
  deployment finds things static tools cannot see (headers, error pages).
- **Build once, deploy everywhere:** passing the same image between jobs avoids "it worked in the test build".
- **Observability must be designed in:** without the shared trace id, logs, metrics and traces are three
  separate stories. Metric label cardinality is an easy mistake (raw paths vs. route templates).
- **Small PRs make reviews useful:** one issue per PR kept each review focused and fast.
- **The supply chain is real:** the pipeline once failed because the `trivy-action@0.28.0` tag had been removed
  upstream. I moved to v0.36.0 pinned to its commit SHA, which also protects against a re-pointed tag.
- **State and replicas:** with 2 pods and an in-memory store, a task created on one pod is not found on the other
  (visible as 404s in Grafana). A real deployment needs shared storage, which is the first next step.
- **Next steps:** persistent database (PostgreSQL + StatefulSet), Helm chart, GitOps with Argo CD, alerting
  rules in Prometheus, cloud deployment.

---

### Presentation plan (~10 min)

1. Problem and goal (1 min) → 2. Architecture diagram (1 min) → 3. Live demo: a PR, the pipeline graph, the
image on ghcr.io (2 min) → 4. `kubectl get all` + Swagger call on localhost:30080 (2 min) → 5. Grafana dashboard
and one Jaeger trace matched to a log line by its trace id (2 min) → 6. Security results (1 min) → 7. Lessons
learned (1 min). Keep screenshots as a backup in case the live demo fails.
