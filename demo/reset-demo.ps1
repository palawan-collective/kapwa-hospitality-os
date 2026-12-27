#Requires -Version 5.1
<#
  Resets the isolated local KAPWA demo database and loads the Isla Verde seed.

  This touches ONLY the local demo Supabase project. It never uses production
  credentials and never targets the hosted Supabase project.

  One command (PowerShell):
    pwsh -File demo\reset-demo.ps1

  If pwsh is not installed:
    powershell -ExecutionPolicy Bypass -File demo\reset-demo.ps1
#>
[CmdletBinding()]
param(
  # Local demo Supabase project (the one created for this build).
  [string]$SupabaseProject = "C:\Users\growp\AppData\Local\hermes\cache\scratch\kapwa-demo-supabase",

  # Local Postgres container for that project.
  [string]$DbContainer = "supabase_db_kapwa-hospitality-os"
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$seedFile = Join-Path $repoRoot "demo\seed.sql"

if (-not (Test-Path $seedFile)) {
  throw "Demo seed not found: $seedFile"
}

if (-not (Test-Path $SupabaseProject)) {
  throw "Local demo Supabase project not found: $SupabaseProject`nStart the demo stack first, or pass -SupabaseProject <path>."
}

$running = docker ps --format "{{.Names}}" | Select-String -SimpleMatch $DbContainer -Quiet
if (-not $running) {
  throw "Local demo database container '$DbContainer' is not running.`nStart the demo Supabase stack first, for example from:`n  cd '$SupabaseProject'`n  npx supabase start"
}

Push-Location $SupabaseProject
try {
  Write-Host "Resetting local demo database..." -ForegroundColor Cyan
  npx --yes supabase db reset --no-seed

  Write-Host "Loading Isla Verde demo seed..." -ForegroundColor Cyan
  docker cp $seedFile "${DbContainer}:/tmp/kapwa-demo-seed.sql" | Out-Null
  docker exec -i $DbContainer psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f /tmp/kapwa-demo-seed.sql
}
finally {
  Pop-Location
}

Write-Host ""
Write-Host "Demo reset complete." -ForegroundColor Green
Write-Host "Next: npm run dev -- --mode demo"
Write-Host "Then open http://localhost:8080 and choose Enter as Admin."