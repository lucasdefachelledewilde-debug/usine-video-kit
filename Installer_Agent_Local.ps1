# Installer_Agent_Local.ps1 - Ollama + Qwen3-Coder + OpenHands (agent de code local)
# A lancer en PowerShell administrateur sur le PC de Lucas.
$ErrorActionPreference = "Continue"
$log = "C:\Users\Public\agent_local.log"
Start-Transcript -Path $log -Force | Out-Null

function Step($t) { Write-Host ""; Write-Host "=== $t ===" -ForegroundColor Cyan }

Step "1/4 Verification d'Ollama"
$ollama = Get-Command ollama -ErrorAction SilentlyContinue
if (-not $ollama) {
  Write-Host "Ollama absent : installation via winget"
  winget install --id Ollama.Ollama -e --accept-package-agreements --accept-source-agreements
  $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
  $ollama = Get-Command ollama -ErrorAction SilentlyContinue
}
if ($ollama) { ollama --version } else { Write-Host "ECHEC : ollama introuvable" -ForegroundColor Red }

Step "2/4 uv (gestionnaire d'outils Python)"
winget install --id astral-sh.uv -e --accept-package-agreements --accept-source-agreements
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User") + ";$env:USERPROFILE\.local\bin"
$uv = Get-Command uv -ErrorAction SilentlyContinue
if ($uv) { uv --version } else { Write-Host "ECHEC : uv introuvable" -ForegroundColor Red }

Step "3/4 OpenHands (agent de code)"
if ($uv) {
  uv tool install --python 3.12 openhands-ai
  $env:Path = "$env:USERPROFILE\.local\bin;$env:Path"
  $oh = Get-Command openhands -ErrorAction SilentlyContinue
  if ($oh) { openhands --version } else { Write-Host "openhands non trouve dans le PATH, voir la sortie uv ci-dessus" -ForegroundColor Yellow }
}

Step "4/4 Modele Qwen3-Coder 30B (environ 19 Go, long)"
if ($ollama) {
  ollama pull qwen3-coder:30b
  ollama list
}

Step "Termine"
Write-Host "Journal complet : $log" -ForegroundColor Green
Stop-Transcript | Out-Null
Read-Host "Appuie sur Entree pour fermer"
