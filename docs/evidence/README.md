# Evidence

Everything here was produced from the running system or downloaded from the CI pipeline run named in
`pipeline-run.txt`.

## Observability (deliverable 5)

| File | Shows |
|---|---|
| `screenshots/03-metrics-endpoint.png`, `metrics-endpoint.txt` | The `/metrics` endpoint: request counter, latency histogram, tasks gauge |
| `screenshots/04-grafana-dashboard.png` | Grafana dashboard: requests/s, p95 latency, 4xx/5xx rate, tasks stored |
| `screenshots/05-prometheus-query.png` | Prometheus query `sum by (path, status) (rate(http_requests_total[1m]))` |
| `screenshots/06-jaeger-search.png`, `screenshots/07-jaeger-trace.png`, `jaeger-trace-id.txt` | OpenTelemetry traces in Jaeger, one request with its child spans |
| `compose-logs.txt`, `k8s-logs.txt`, `sample-logs.jsonl` | Structured JSON logs (requests and errors) with `trace_id` |

## Security (deliverable 6)

| File | Shows |
|---|---|
| `sast/bandit.txt`, `sast/bandit.sarif`, `bandit-local.txt` | Bandit SAST: 0 issues |
| `sast/semgrep.sarif` | Semgrep SAST (`p/python`, `p/owasp-top-ten`): 0 findings |
| `codeql-open-alerts.txt`, `screenshots/11-github-code-scanning.png` | GitHub CodeQL: 0 open alerts |
| `trivy/trivy-report.txt` | Trivy image scan (HIGH/CRITICAL) |
| `dast/zap-report.html`, `dast/zap-report.md`, `dast/zap-report.json` | OWASP ZAP API scan against the API deployed in kind |
| `dast/app-logs.jsonl` | The API's logs during the ZAP scan |

## Deployment and CI/CD (deliverables 2–4)

| File | Shows |
|---|---|
| `screenshots/08-github-pipeline.png`, `pipeline-run.txt` | Green pipeline on `main`: tests, SAST, build + Trivy, deploy to kind + ZAP, push |
| `tests/junit.xml`, `pytest-local.txt`, `pytest-windows.txt` | Test results (CI, Linux, Windows) |
| `k8s-get-all.txt`, `k8s-describe-deployment.txt`, `k8s-health.txt` | Kubernetes deployment running locally (Docker Desktop) |
| `screenshots/01-swagger-docker.png`, `screenshots/02-swagger-kubernetes.png` | API served by Docker Compose (port 8000) and by Kubernetes (NodePort 30080) |

## GitHub workflow

| File | Shows |
|---|---|
| `screenshots/09-github-issues.png` | Issues with labels and milestone |
| `screenshots/10-github-pull-requests.png` | One pull request per task, each closing its issue |
