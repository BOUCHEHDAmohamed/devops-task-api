#!/usr/bin/env bash
# Creates the project's GitHub issues, labels and a milestone with the GitHub CLI (gh).
# Run once, from the repository folder, after `gh auth login`.
set -euo pipefail

for l in "setup:#c5def5" "backend:#0e8a16" "testing:#fbca04" "docker:#1d76db" "kubernetes:#326ce5" \
         "ci-cd:#5319e7" "observability:#f9d0c4" "security:#d93f0b" "docs:#0075ca"; do
  gh label create "${l%%:*}" --color "${l##*:}" --force >/dev/null
done
gh api repos/{owner}/{repo}/milestones -f title="v1.0 - DevOps project" >/dev/null 2>&1 || true

issue() {  # issue <title> <labels> <body>
  gh issue create --title "$1" --label "$2" --milestone "v1.0 - DevOps project" --body "$3"
}

issue "Project setup: repo structure, dependencies, templates" "setup" "- [ ] .gitignore, pyproject.toml (ruff, pytest)
- [ ] requirements.txt / requirements-dev.txt with pinned versions
- [ ] Pull request and issue templates"

issue "Backend: Task REST API (CRUD) with observability hooks" "backend,observability" "- [ ] FastAPI app under 150 lines
- [ ] GET/POST /tasks, GET/PUT/DELETE /tasks/{id}, GET /health
- [ ] Prometheus metrics: request count, latency histogram, tasks gauge (/metrics)
- [ ] Structured JSON logs for requests and errors
- [ ] OpenTelemetry tracing + X-Trace-Id header"

issue "Unit tests for the API" "testing" "- [ ] CRUD happy paths
- [ ] 404 and validation (422) errors
- [ ] /metrics content, trace header, JSON log format"

issue "Observability stack: Prometheus, Grafana dashboard, Jaeger" "observability" "- [ ] Prometheus scrape config
- [ ] Grafana datasource + dashboard (req/s, p95 latency, errors, tasks)
- [ ] Traffic generator scripts"

issue "Containerize the API (Dockerfile + Docker Compose)" "docker" "- [ ] Multi-stage Dockerfile, non-root user, healthcheck
- [ ] .dockerignore
- [ ] docker-compose.yml with API, Prometheus, Grafana, Jaeger"

issue "Kubernetes manifests (minikube / kind)" "kubernetes" "- [ ] Namespace, ConfigMap, Deployment (probes, limits, securityContext)
- [ ] NodePort Service, HPA
- [ ] Prometheus + Jaeger in the cluster, kustomization.yaml"

issue "CI/CD pipeline with GitHub Actions" "ci-cd,security" "- [ ] Lint + tests + line-count check
- [ ] SAST: Bandit + Semgrep
- [ ] Build image + Trivy scan
- [ ] Deploy to kind + smoke test
- [ ] DAST: OWASP ZAP API scan
- [ ] Push image to GitHub Container Registry on main"

issue "Extra security: CodeQL, Dependabot, security policy" "security" "- [ ] CodeQL workflow
- [ ] Dependabot for pip, Docker and Actions
- [ ] SECURITY.md"

issue "Documentation: README with setup, Docker, Kubernetes and API examples" "docs" "- [ ] Local run guide
- [ ] Docker / Compose usage
- [ ] Kubernetes guide
- [ ] API examples (curl + PowerShell)"

issue "Final report and presentation" "docs" "- [ ] Report (1-2 pages): architecture, tools, observability, security, Kubernetes, lessons learned
- [ ] Evidence: screenshots of dashboard, logs, traces, scans
- [ ] Slides for the ~10 min presentation"

echo "Issues created. Optional: create a GitHub Project board and add them (gh project create / web UI)."
