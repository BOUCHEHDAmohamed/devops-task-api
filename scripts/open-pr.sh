#!/usr/bin/env bash
# Opens one dedicated Pull Request per task (= per issue).
# All project files are already in this folder; each step commits only the files of that task
# on its own branch, pushes it and opens a PR that closes the matching issue.
#
# Usage:  ./scripts/open-pr.sh <step>      (steps 1..10, in order)
# After each PR: wait for CI, get it reviewed, merge it on GitHub, then run the next step.
set -euo pipefail
STEP=${1:?"usage: $0 <step 1-10>"}

case $STEP in
  1)  BR=chore/project-setup;   MSG="chore: project setup and templates"
      FILES=".gitignore .gitattributes pyproject.toml requirements.txt requirements-dev.txt .github/pull_request_template.md .github/ISSUE_TEMPLATE";;
  2)  BR=feat/task-api;         MSG="feat: task REST API with metrics, JSON logs and tracing"; FILES="app";;
  3)  BR=test/unit-tests;       MSG="test: unit tests for the API"; FILES="tests";;
  4)  BR=feat/observability;    MSG="feat: Prometheus, Grafana dashboard and Jaeger config"
      FILES="observability scripts/generate-traffic.sh scripts/generate-traffic.ps1";;
  5)  BR=feat/docker;           MSG="build: Dockerfile and docker-compose stack"; FILES="Dockerfile .dockerignore docker-compose.yml";;
  6)  BR=feat/kubernetes;       MSG="deploy: Kubernetes manifests"; FILES="k8s";;
  7)  BR=ci/pipeline;           MSG="ci: build, test, SAST, deploy to kind, DAST, push"; FILES=".github/workflows/ci-cd.yml";;
  8)  BR=sec/codeql-dependabot; MSG="security: CodeQL, Dependabot and security policy"
      FILES=".github/workflows/codeql.yml .github/dependabot.yml SECURITY.md";;
  9)  BR=docs/readme;           MSG="docs: README, guide and peer review notes"
      FILES="README.md setup.ps1 RUN-SETUP.bat docs/GUIDE.md docs/PEER_REVIEW.md scripts/create-issues.sh scripts/open-pr.sh";;
  10) BR=docs/report;           MSG="docs: final report and evidence"; FILES="docs/REPORT.md docs/evidence setup.ps1 scripts/open-pr.sh";;
  *)  echo "unknown step $STEP"; exit 1;;
esac

# "update" mode: push the current version of this task's files to its already-open PR branch
if [ "${2:-}" = "update" ]; then
  tmp=$(mktemp -d)
  # shellcheck disable=SC2086
  for f in $FILES; do mkdir -p "$tmp/$(dirname "$f")"; cp -r "$f" "$tmp/$(dirname "$f")/"; done
  # shellcheck disable=SC2086
  for f in $FILES; do rm -rf "$f"; done
  git fetch origin "$BR"
  git checkout -B "$BR" "origin/$BR"
  cp -r "$tmp"/. .
  # shellcheck disable=SC2086
  git add $FILES
  git commit -m "fix: update $BR" || true
  git push origin "$BR"
  git checkout main
  cp -r "$tmp"/. .
  exit 0
fi

git checkout main
git pull --ff-only origin main || true
git checkout -b "$BR"
# shellcheck disable=SC2086
git add $FILES
git commit -m "$MSG (closes #$STEP)"
git push -u origin "$BR"
gh pr create --base main --head "$BR" --title "$MSG" \
  --body "Closes #$STEP

## What
$MSG

## How to test
See README.md. CI runs automatically on this PR.

## Checklist
- [x] Code builds and tests pass locally
- [x] One task per PR
- [ ] Reviewed by a classmate"
git checkout main
