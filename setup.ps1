# One-shot setup for the DevOps project (Mohamed Bouchehda).
# Runs: tests -> GitHub repo + issues -> one PR per task (merged after CI) -> Docker Compose -> Kubernetes.
# Start it with RUN-SETUP.bat. Safe to re-run: finished steps are skipped.
$ErrorActionPreference = "Continue"   # native tools are checked with $LASTEXITCODE
Set-Location $PSScriptRoot
$Bash = "C:\Program Files\Git\bin\bash.exe"
New-Item -ItemType Directory -Force reports | Out-Null
Start-Transcript -Path reports\setup-log.txt -Append | Out-Null

function Step($m) { Write-Host "`n==== $m ====" -ForegroundColor Cyan }
function Done($m) { Write-Host "  OK  $m" -ForegroundColor Green }
function Refresh-Path {
  $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
}
function Sync-Main {
  # Bring local main up to date even when untracked copies of merged files are in the way.
  $keep = "setup.ps1", "RUN-SETUP.bat", "scripts/open-pr.sh"
  New-Item -ItemType Directory -Force reports\keep\scripts | Out-Null
  foreach ($k in $keep) { if (Test-Path $k) { Copy-Item $k "reports\keep\$k" -Force } }
  git checkout main 2>$null | Out-Null
  git fetch origin main 2>$null | Out-Null
  foreach ($f in (git ls-tree -r --name-only origin/main)) {
    if ((Test-Path -LiteralPath $f) -and -not (git ls-files -- $f)) { Remove-Item -LiteralPath $f -Force }
  }
  git merge --ff-only origin/main 2>$null | Out-Null
  foreach ($k in $keep) { if (Test-Path "reports\keep\$k") { Copy-Item "reports\keep\$k" $k -Force } }
}
function Fail($m) { Write-Host "`n  STOPPED: $m" -ForegroundColor Red; Stop-Transcript | Out-Null; Read-Host "Press Enter to close"; exit 1 }

# ---------------------------------------------------------------- 1
Step "1/8 Folder layout"
if (Test-Path _github) {
  if (-not (Test-Path .github)) { Rename-Item _github .github } else { Copy-Item _github\* .github -Recurse -Force; Remove-Item _github -Recurse -Force }
}
Done ".github folder in place"

# ---------------------------------------------------------------- 2
Step "2/8 Tools"
if (-not (Test-Path $Bash)) { Fail "Git Bash not found at $Bash" }
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
  Write-Host "  Installing GitHub CLI with winget..."
  winget install --id GitHub.cli -e --silent --accept-source-agreements --accept-package-agreements
  Refresh-Path
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Fail "GitHub CLI (gh) could not be installed" }
Done "git, gh, python found"

# ---------------------------------------------------------------- 3
Step "3/8 Local tests"
if (-not (Test-Path .venv)) { py -3.12 -m venv .venv }
.\.venv\Scripts\python -m pip install -q --upgrade pip
.\.venv\Scripts\python -m pip install -q -r requirements-dev.txt
.\.venv\Scripts\python -m pytest -v -p no:cacheprovider 2>&1 | Tee-Object -FilePath docs\evidence\pytest-windows.txt
if ($LASTEXITCODE -ne 0) { Fail "tests failed" }
Done "12 tests passed"

# ---------------------------------------------------------------- 4
Step "4/8 GitHub sign-in"
gh auth status 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
  Write-Host "  A browser page will open. Sign in to GitHub and enter the code shown here." -ForegroundColor Yellow
  gh auth login --hostname github.com --git-protocol https --web --scopes "repo,workflow,project"
}
gh auth setup-git
$GhUser = gh api user -q .login
$GhId = gh api user -q .id
Done "signed in as $GhUser"

# ---------------------------------------------------------------- 5
Step "5/8 Registry"
$Img = "ghcr.io/$($GhUser.ToLower())/task-api"
Remove-Item reports\dockerhub-user.txt -ErrorAction SilentlyContinue
Done "images will be published to $Img (GitHub Container Registry, no extra account needed)"

# ---------------------------------------------------------------- 6
Step "6/8 Repository, secrets, issues"
if (-not (Test-Path .git)) { git init -b main | Out-Null }
git config user.name "Mohamed Bouchehda"
git config user.email "$GhId+$GhUser@users.noreply.github.com"
git config core.autocrlf false
git rev-parse --verify HEAD 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { git commit --allow-empty -m "Initial commit" | Out-Null }
git remote get-url origin 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
  gh repo create devops-task-api --public --description "DevOps end-to-end project: REST API, CI/CD, Docker, Kubernetes, observability, SAST/DAST" --source . --remote origin --push
} else { git push -u origin main }

Done "repo https://github.com/$GhUser/devops-task-api ready"

$issueCount = (gh issue list --state all --limit 50 --json number | ConvertFrom-Json).Count
if ($issueCount -eq 0) { & $Bash scripts/create-issues.sh; if ($LASTEXITCODE -ne 0) { Fail "issue creation failed" } }
Done "issues #1-#10 exist"

# ---------------------------------------------------------------- 7
Step "7/8 One pull request per task (steps 1-9)"
$branches = @{1="chore/project-setup";2="feat/task-api";3="test/unit-tests";4="feat/observability";5="feat/docker";
              6="feat/kubernetes";7="ci/pipeline";8="sec/codeql-dependabot";9="docs/readme";10="docs/report"}
Sync-Main
foreach ($i in 1..9) {
  $br = $branches[$i]
  $state = gh pr list --head $br --state all --json state -q ".[0].state" 2>$null
  if ($state -eq "MERGED") { Done "step $i already merged"; continue }
  if (-not $state) {
    & $Bash scripts/open-pr.sh $i
    if ($LASTEXITCODE -ne 0) { Fail "could not open PR for step $i" }
  } elseif ($state -eq "OPEN") {
    & $Bash scripts/open-pr.sh $i update
    if ($LASTEXITCODE -ne 0) { Fail "could not update PR for step $i" }
  }
  if ($i -ge 7) {
    Write-Host "  Waiting for CI on $br (the full pipeline takes about 10 minutes)..."
    Start-Sleep -Seconds 30
    gh pr checks $br --watch --interval 30
    if ($LASTEXITCODE -ne 0) { Fail "CI failed on $br. Open the PR on GitHub, check the failed job, then re-run this script." }
  }
  gh pr merge $br --squash --delete-branch
  if ($LASTEXITCODE -ne 0) { Fail "merge failed for $br" }
  Sync-Main
  Done "step $i merged"
}

# ---------------------------------------------------------------- 8
Step "8/8 Run the stack (Docker Compose + Kubernetes)"
docker info 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
  Write-Host "  Starting Docker Desktop..."
  Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"
  for ($t = 0; $t -lt 40; $t++) { Start-Sleep 5; docker info 2>$null | Out-Null; if ($LASTEXITCODE -eq 0) { break } }
}
docker info 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { Fail "Docker Desktop is not running" }

docker compose up --build -d
Start-Sleep -Seconds 15
.\scripts\generate-traffic.ps1 -Rounds 40
docker compose logs api --tail 30 | Out-File -Encoding utf8 docs\evidence\compose-logs.txt
Done "Compose stack running"

$ctx = kubectl config get-contexts -o name 2>$null
if ($ctx -match "docker-desktop") {
  kubectl config use-context docker-desktop | Out-Null
  docker manifest inspect "$($Img):latest" 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) { $img = "$($Img):latest" } else { docker build -t task-api:local . ; $img = "task-api:local" }
  kubectl apply -k k8s/
  kubectl -n task-api set image deployment/task-api task-api=$img
  kubectl -n task-api rollout status deployment/task-api --timeout=180s
  kubectl -n task-api get all | Tee-Object -FilePath docs\evidence\k8s-get-all.txt
  .\scripts\generate-traffic.ps1 -Base http://localhost:30080 -Rounds 10
  Done "Kubernetes deployment running (image $img) at http://localhost:30080/docs"
} else {
  Write-Host "  Kubernetes is not enabled in Docker Desktop (Settings > Kubernetes > Enable). Re-run this script after enabling it." -ForegroundColor Yellow
}

Step "Step 10 PR: report + evidence (left open for your classmate's review)"
Sync-Main
$state10 = gh pr list --head docs/report --state all --json state -q ".[0].state" 2>$null
if (-not $state10) { & $Bash scripts/open-pr.sh 10 } elseif ($state10 -eq "OPEN") { & $Bash scripts/open-pr.sh 10 update }
Done "PR for step 10 is open: ask your classmate to review it, then merge it"

Start-Process "http://localhost:8000/docs"
Start-Process "http://localhost:3000/d/task-api"
Start-Process "http://localhost:16686/search?service=task-api"
Start-Process "http://localhost:9090/graph?g0.expr=rate(http_requests_total%5B1m%5D)&g0.tab=0"
Start-Process "https://github.com/$GhUser/devops-task-api"

Write-Host "`nALL DONE." -ForegroundColor Green
Write-Host "Left for you: screenshots in docs\evidence (see docs\GUIDE.md section 6), your classmate's review on the step-10 PR, the report <fill in> values."
Stop-Transcript | Out-Null
Read-Host "Press Enter to close"
