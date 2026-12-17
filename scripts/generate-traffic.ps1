# Windows PowerShell version of generate-traffic.sh
# Usage: .\scripts\generate-traffic.ps1 [-Base http://localhost:8000] [-Rounds 30]
param([string]$Base = "http://localhost:8000", [int]$Rounds = 30)
for ($i = 1; $i -le $Rounds; $i++) {
  Invoke-RestMethod -Method Post -Uri "$Base/tasks" -ContentType "application/json" -Body "{`"title`":`"task $i`"}" | Out-Null
  Invoke-RestMethod -Uri "$Base/tasks" | Out-Null
  Invoke-RestMethod -Uri "$Base/tasks/$i" | Out-Null
  Invoke-RestMethod -Method Put -Uri "$Base/tasks/$i" -ContentType "application/json" -Body "{`"title`":`"task $i`",`"done`":true}" | Out-Null
  try { Invoke-RestMethod -Uri "$Base/tasks/9999" | Out-Null } catch {}   # 404 on purpose
  if ($i % 3 -eq 0) { Invoke-RestMethod -Method Delete -Uri "$Base/tasks/$i" | Out-Null }
  Start-Sleep -Milliseconds 200
}
Write-Host "Done: $Rounds rounds sent to $Base"
