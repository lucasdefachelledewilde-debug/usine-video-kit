# Installer_Agent_Local_v2.ps1
# Agent IA local avec controle du PC : Ollama + Qwen3.6-35B-A3B + OpenHands Agent Canvas (sans Docker)
# A lancer en PowerShell administrateur sur le PC de Lucas (Windows 11, RTX 4060 8 Go, 32 Go RAM)
$ErrorActionPreference = "Continue"
$log = "C:\Users\Public\agent_local_v2.log"
try { Start-Transcript -Path $log -Force | Out-Null } catch {}

function Step($t) { Write-Host ""; Write-Host "=== $t ===" -ForegroundColor Cyan }
function Refresh-Path {
  $m = [System.Environment]::GetEnvironmentVariable("Path","Machine")
  $u = [System.Environment]::GetEnvironmentVariable("Path","User")
  $env:Path = "$m;$u;$env:USERPROFILE\.local\bin;$env:APPDATA\npm"
}

Step "0/7 Verification du systeme"
Write-Host "Utilisateur : $env:USERNAME - Dossier : $env:USERPROFILE"
try { Get-CimInstance Win32_VideoController | Select-Object Name | Format-Table -AutoSize | Out-String | Write-Host } catch {}
try { Get-CimInstance Win32_ComputerSystem | Select-Object @{n='RAM_Go';e={[math]::Round($_.TotalPhysicalMemory/1GB,1)}} | Format-Table -AutoSize | Out-String | Write-Host } catch {}

Step "1/7 Point de restauration Windows"
try {
  Enable-ComputerRestore -Drive "C:\" -ErrorAction SilentlyContinue
  Checkpoint-Computer -Description "Avant installation agent IA local" -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
  Write-Host "Point de restauration cree."
} catch { Write-Host "Point de restauration non cree (protection systeme inactive ?). On continue." -ForegroundColor Yellow }

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
  Write-Host "winget introuvable. Installez App Installer depuis le Microsoft Store puis relancez." -ForegroundColor Red
  exit 1
}

Step "2/7 Node.js 24 ou plus (necessaire a Agent Canvas)"
Refresh-Path
$nodeOk = $false
$node = Get-Command node -ErrorAction SilentlyContinue
if ($node) {
  $v = (node --version) -replace '^v',''
  $major = [int]($v.Split('.')[0])
  if ($major -ge 24) { $nodeOk = $true }
  Write-Host "Node detecte : v$v"
}
if (-not $nodeOk) {
  Write-Host "Installation de Node.js LTS via winget..."
  winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements
  Refresh-Path
  $node = Get-Command node -ErrorAction SilentlyContinue
  if ($node) { Write-Host "Node installe : $(node --version)" }
  if (-not $node) { Write-Host "ECHEC : node introuvable. Fermez et rouvrez PowerShell en administrateur puis relancez ce script." -ForegroundColor Red; exit 1 }
}

Step "3/7 uv (gestionnaire Python utilise par le serveur d'agent)"
Refresh-Path
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
  winget install --id astral-sh.uv -e --accept-package-agreements --accept-source-agreements
  Refresh-Path
}
if (Get-Command uv -ErrorAction SilentlyContinue) { Write-Host "uv : $(uv --version)" } else { Write-Host "ECHEC : uv introuvable." -ForegroundColor Red; exit 1 }

Step "4/7 OpenHands Agent Canvas (interface + agent, SANS Docker)"
npm install -g @openhands/agent-canvas
Refresh-Path
$ac = Get-Command agent-canvas -ErrorAction SilentlyContinue
if ($ac) { Write-Host "agent-canvas installe : $($ac.Source)" } else { Write-Host "ECHEC : agent-canvas introuvable dans le PATH." -ForegroundColor Red; exit 1 }

Step "5/7 Ollama et variables de contexte"
if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) {
  winget install --id Ollama.Ollama -e --accept-package-agreements --accept-source-agreements
  Refresh-Path
}
if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) { Write-Host "ECHEC : ollama introuvable." -ForegroundColor Red; exit 1 }
Write-Host "Ollama : $(ollama --version 2>&1 | Out-String)"

$envVars = @{
  "OLLAMA_CONTEXT_LENGTH" = "32768"
  "OLLAMA_KEEP_ALIVE" = "-1"
  "OLLAMA_HOST" = "127.0.0.1:11434"
  "OLLAMA_FLASH_ATTENTION" = "1"
  "OLLAMA_KV_CACHE_TYPE" = "q4_0"
  "OLLAMA_MAX_LOADED_MODELS" = "1"
  "OLLAMA_NUM_PARALLEL" = "1"
}
foreach ($k in $envVars.Keys) {
  [Environment]::SetEnvironmentVariable($k, $envVars[$k], "User")
  Set-Item -Path "Env:$k" -Value $envVars[$k]
}
Write-Host "Variables Ollama enregistrees (contexte 32K, cache KV q4_0, un seul modele en memoire)."

function Test-Ollama { try { Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/tags" -TimeoutSec 3 | Out-Null; return $true } catch { return $false } }
if (-not (Test-Ollama)) {
  Write-Host "Demarrage du serveur Ollama..."
  Start-Process -FilePath "ollama" -ArgumentList "serve" -WindowStyle Hidden
  Start-Sleep -Seconds 6
}
if (-not (Test-Ollama)) { Write-Host "ATTENTION : le serveur Ollama ne repond pas encore. Ouvrez l'application Ollama depuis le menu Demarrer puis relancez le script (les modeles deja telecharges ne seront pas retelecharges)." -ForegroundColor Yellow }

Step "6/7 Modele principal : Qwen3.6-35B-A3B (23 Go, long telechargement)"
ollama pull qwen3.6:35b
Write-Host ""
Write-Host "Modele de secours rapide : Qwen3.5-9B (7 Go, tient entierement dans les 8 Go de VRAM)"
ollama pull qwen3.5:9b
Write-Host ""
ollama list

Step "7/7 Raccourci de demarrage"
$launcherDir = "$env:USERPROFILE\IA_SOCIAL\agent"
New-Item -ItemType Directory -Force -Path $launcherDir | Out-Null
$cmd = @"
@echo off
title Agent IA local - Le Labo
set OLLAMA_CONTEXT_LENGTH=32768
set OLLAMA_KEEP_ALIVE=-1
set OLLAMA_HOST=127.0.0.1:11434
set OLLAMA_FLASH_ATTENTION=1
set OLLAMA_KV_CACHE_TYPE=q4_0
set OLLAMA_MAX_LOADED_MODELS=1
set OLLAMA_NUM_PARALLEL=1
set LLM_MODEL=openai/qwen3.6:35b
set LLM_BASE_URL=http://127.0.0.1:11434/v1
set LLM_API_KEY=local-llm
cd /d "$env:USERPROFILE\IA_SOCIAL"
call agent-canvas
pause
"@
Set-Content -Path "$launcherDir\Demarrer_Agent_IA.cmd" -Value $cmd -Encoding ASCII
try {
  $ws = New-Object -ComObject WScript.Shell
  $lnk = $ws.CreateShortcut("$env:USERPROFILE\Desktop\Agent IA local.lnk")
  $lnk.TargetPath = "$launcherDir\Demarrer_Agent_IA.cmd"
  $lnk.WorkingDirectory = "$env:USERPROFILE\IA_SOCIAL"
  $lnk.Save()
  Write-Host "Raccourci cree sur le Bureau : Agent IA local"
} catch { Write-Host "Raccourci non cree ; lance $launcherDir\Demarrer_Agent_IA.cmd" -ForegroundColor Yellow }

Write-Host ""
Write-Host "INSTALLATION TERMINEE. Journal : $log" -ForegroundColor Green
Write-Host "1) Double-clique sur le raccourci 'Agent IA local' du Bureau. Le navigateur ouvre http://localhost:8000"
Write-Host "2) Dans l'assistant : Settings > LLM > onglet Advanced, puis :"
Write-Host "   Model / Custom model : openai/qwen3.6:35b"
Write-Host "   Base URL : http://localhost:11434/v1"
Write-Host "   API key : local-llm"
Write-Host "3) Ouvre un dossier de travail et ecris ta demande en francais."
try { Stop-Transcript | Out-Null } catch {}
Read-Host "Appuie sur Entree pour fermer"
