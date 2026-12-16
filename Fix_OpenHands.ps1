# Fix_OpenHands.ps1 v2 - installe le bon paquet : openhands (CLI officiel)
$ErrorActionPreference = "Continue"
$log = "C:\Users\Public\openhands_fix.log"
Start-Transcript -Path $log -Force | Out-Null
$env:Path = "$env:USERPROFILE\.local\bin;" + [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")

Write-Host "=== 1. Nettoyage de l'ancien paquet ===" -ForegroundColor Cyan
uv tool uninstall openhands-ai 2>$null
uv tool uninstall openhands 2>$null

Write-Host "=== 2. Installation du CLI openhands (Python 3.12) ===" -ForegroundColor Cyan
uv tool install --force --python 3.12 openhands

Write-Host "=== 3. Verification ===" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.local\bin" | Out-Null
Get-ChildItem "$env:USERPROFILE\.local\bin" -ErrorAction SilentlyContinue | Select-Object Name
$exe = "$env:USERPROFILE\.local\bin\openhands.exe"
if (Test-Path $exe) {
  Write-Host "OK : $exe" -ForegroundColor Green
  & $exe --version
} elseif (Get-Command openhands -ErrorAction SilentlyContinue) {
  Write-Host "OK : openhands dans le PATH" -ForegroundColor Green
  openhands --version
} else {
  Write-Host "=== 4. Repli : execution directe sans installation ===" -ForegroundColor Yellow
  uvx --python 3.12 --from openhands-ai openhands --version
}

uv tool list
Write-Host "Journal : $log" -ForegroundColor Green
Write-Host "Pour lancer l'agent : openhands   (ou %USERPROFILE%\.local\bin\openhands.exe)" -ForegroundColor Cyan
Stop-Transcript | Out-Null
Read-Host "Appuie sur Entree pour fermer"
