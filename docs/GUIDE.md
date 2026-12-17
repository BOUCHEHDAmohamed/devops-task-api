# Step-by-step guide: from this folder to a graded project

Everything technical is ready in this folder. The steps below are the ones that need **your own
account** (GitHub), **a classmate** (peer review) and **your machine** (Docker, minikube).
Follow them in order. Estimated time: 3–4 hours, plus waiting for reviews.

## 0. Install the tools (Windows)

| Tool | Why | Get it |
|---|---|---|
| Git for Windows (includes **Git Bash**) | version control, runs the `.sh` scripts | https://git-scm.com |
| GitHub CLI `gh` | creates issues and PRs from the terminal | https://cli.github.com |
| Docker Desktop | build/run containers, needed by minikube | https://www.docker.com/products/docker-desktop |
| minikube + kubectl | local Kubernetes | https://minikube.sigs.k8s.io/docs/start/ |
| Python 3.12 | run the API and tests locally | https://www.python.org |

Check: `git --version`, `gh --version`, `docker version`, `minikube version`, `kubectl version --client`.

## 1. Test everything locally first

Open **Git Bash** in this folder. If you see a folder named `_github`, rename it first: GitHub only reads
workflows and templates from `.github`.

```bash
[ -d _github ] && mv _github .github      # only needed once
python -m venv .venv && source .venv/Scripts/activate
pip install -r requirements-dev.txt
pytest -v                          # 12 tests should pass
uvicorn app.main:app --port 8000   # open http://localhost:8000/docs, then Ctrl+C
```

## 2. Create the GitHub repository and the issues

```bash
gh auth login                                   # once
git init -b main
git commit --allow-empty -m "Initial commit"
gh repo create devops-task-api --public --source . --push
./scripts/create-issues.sh                      # creates issues #1..#10, labels, milestone
```

Then, on GitHub: **Projects → New project → Board**, name it "DevOps project", and add the 10 issues
(columns: Todo / In progress / Done). Move cards as you go: this is graded under "GitHub workflow".

> The issues must be created **before** any PR so that issue numbers are #1–#10 (issues and PRs share the
> same numbering on GitHub).

## 3. Container registry

The image is published to **GitHub Container Registry** (`ghcr.io/bouchehdamohamed/task-api`) by the pipeline with the built-in
`GITHUB_TOKEN`, so no secret is needed. After the first push, make the package public so anyone (and
minikube) can pull it: GitHub profile → Packages → task-api → Package settings → Change visibility → Public.

## 4. One Pull Request per task

Also optional but recommended: Settings → Branches → add a rule for `main`
("Require a pull request before merging", "Require status checks to pass").

For each step from 1 to 10:

```bash
./scripts/open-pr.sh 1        # creates branch, commits that task's files, pushes, opens the PR
```

Then on GitHub: wait for the checks, ask for a review, **Squash and merge**, move the card to Done,
and run the next step (`./scripts/open-pr.sh 2`, …).

| Step | Branch | Issue |
|---|---|---|
| 1 | chore/project-setup | Project setup |
| 2 | feat/task-api | Backend API + observability hooks |
| 3 | test/unit-tests | Unit tests |
| 4 | feat/observability | Prometheus / Grafana / Jaeger |
| 5 | feat/docker | Dockerfile + Compose |
| 6 | feat/kubernetes | Kubernetes manifests |
| 7 | ci/pipeline | CI/CD (full pipeline runs from here on) |
| 8 | sec/codeql-dependabot | CodeQL, Dependabot, SECURITY.md |
| 9 | docs/readme | README + guides |
| 10 | docs/report | Report + evidence |

After step 7 is merged, the push to `main` runs the complete pipeline and **publishes the image to
GitHub Container Registry**. Check it on the Actions tab and under Packages on your GitHub profile.

## 5. Peer review (graded on the feedback YOU give)

- Add your classmate as a reviewer on at least one of your PRs (PR page → Reviewers), and ask them to
  add you on one of theirs.
- Review **their** PR seriously: read [`PEER_REVIEW.md`](PEER_REVIEW.md) for a checklist and examples
  of constructive comments. Leave inline comments on specific lines plus a summary, then choose
  "Comment", "Approve" or "Request changes".
- Reply to the comments you receive on your PR; if you change something, push a new commit to the same branch.

## 6. Run the stack with Docker Compose and collect evidence

```bash
docker compose up --build -d
./scripts/generate-traffic.sh 
```

Take these screenshots and put them in `docs/evidence/` (before step 10's PR):

| File | What to capture |
|---|---|
| `grafana-dashboard.png` | http://localhost:3000 → Dashboards → Task API (all 4 panels with data) |
| `prometheus-query.png` | http://localhost:9090 → query `rate(http_requests_total[1m])` → Graph |
| `jaeger-trace.png` | http://localhost:16686 → service `task-api` → open one POST /tasks trace (shows the `store.create` child span) |
| `logs.png` | `docker compose logs api` showing the JSON lines |
| `metrics-endpoint.png` | http://localhost:8000/metrics in the browser |

## 7. Deploy on minikube and collect evidence

```bash
minikube start
kubectl apply -k k8s/
kubectl -n task-api set image deployment/task-api task-api=ghcr.io/bouchehdamohamed/task-api:latest
kubectl -n task-api rollout status deployment/task-api
kubectl -n task-api get all
minikube service task-api -n task-api --url     # open <url>/docs
```

Screenshots: `k8s-get-all.png` (output of `kubectl -n task-api get all`) and `k8s-api.png` (Swagger UI opened
through minikube).

## 8. Security evidence

From the GitHub Actions run of `main`:
- Download the artifacts `sast-reports`, `trivy-report`, `dast-report` and add `zap-report.html` /
  `zap-report.md` and the Bandit/Semgrep outputs to `docs/evidence/`.
- Screenshot the **Security → Code scanning** tab (`security-tab.png`) and the pipeline graph
  (`pipeline.png`).

## 9. Bonus: cloud deployment (optional)

The same image runs on any free container platform. The simplest is **Render** or **Koyeb**:
new Web Service → "Deploy an existing image" → `ghcr.io/bouchehdamohamed/task-api:latest`, port 8000,
health check `/health`. Then run a ZAP baseline against the public URL from your machine:

```bash
docker run --rm -t ghcr.io/zaproxy/zaproxy:stable zap-api-scan.py -t https://<your-app-url>/openapi.json -f openapi
```

## 10. Report and presentation

- Fill in the `<links>` in [`REPORT.md`](REPORT.md), and export it to PDF if your teacher wants a PDF
  (e.g. open it in VS Code → "Markdown PDF" extension, or paste it into Word).
- Presentation (~10 min): suggested plan in REPORT.md, section "Presentation plan".
