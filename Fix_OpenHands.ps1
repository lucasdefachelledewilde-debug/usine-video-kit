# Fix_OpenHands.ps1 - reparation de l'installation d'OpenHands
$ErrorActionPreference = "Continue"
$log = "C:\Users\Public\openhands_fix.log"
Start-Transcript -Path $log -Force | Out-Null
$env:Path = "$env:USERPROFILE\.local\bin;" + [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")

Write-Host "=== 1. Dossier des binaires uv ===" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.local\bin" | Out-Null
Get-ChildItem "$env:USERPROFILE\.local\bin" -ErrorAction SilentlyContinue | Select-Object Name

Write-Host "=== 2. Nettoyage puis nouvelle installation ===" -ForegroundColor Cyan
uv tool uninstall openhands-ai 2>$null
uv tool install --force --python 3.12 openhands-ai
$ok = $false
if (Test-Path "$env:USERPROFILE\.local\bin\openhands.exe") { $ok = $true }

if (-not $ok) {
  Write-Host "=== 3. Repli : environnement dedie dans D:\IA_SOCIAL ===" -ForegroundColor Yellow
  New-Item -ItemType Directory -Force -Path "D:\IA_SOCIAL" | Out-Null
  uv python install 3.12
  uv venv "D:\IA_SOCIAL\openhands-env" --python 3.12 --clear
  uv pip install --python "D:\IA_SOCIAL\openhands-env\Scripts\python.exe" openhands-ai
  if (Test-Path "D:\IA_SOCIAL\openhands-env\Scripts\openhands.exe") { $ok = $true }
}

Write-Host "=== 4. Verification ===" -ForegroundColor Cyan
Get-ChildItem "$env:USERPROFILE\.local\bin" -ErrorAction SilentlyContinue | Select-Object Name
if (Test-Path "D:\IA_SOCIAL\openhands-env\Scripts\openhands.exe") {
  & "D:\IA_SOCIAL\openhands-env\Scripts\openhands.exe" --version
} elseif (Get-Command openhands -ErrorAction SilentlyContinue) {
  openhands --version
} else {
  Write-Host "ECHEC : openhands toujours absent" -ForegroundColor Red
}
uv tool list
Write-Host "Journal : $log" -ForegroundColor Green
Stop-Transcript | Out-Null
Read-Host "Appuie sur Entree pour fermer"
