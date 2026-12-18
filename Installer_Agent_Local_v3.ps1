# Installer_Agent_Local_v3.ps1
# Installation renforcee : Ollama + Qwen3.6-35B-A3B + OpenHands Agent Canvas (Windows natif, sans Docker)
# Pour Windows 11 x64, RTX 4060 8 Go, 32 Go de RAM. A lancer en PowerShell administrateur.
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
$log = "$env:PUBLIC\agent_local_v3.log"
try { Start-Transcript -Path $log -Force | Out-Null } catch {}

function Say($m, $c = "Gray") { Write-Host $m -ForegroundColor $c }
function Step($t) { Write-Host ""; Say "=== $t ===" Cyan }
function Stop-Here($m) {
  Say ""
  Say "ECHEC : $m" Red
  Say "Journal complet : $log" Yellow
  try { Stop-Transcript | Out-Null } catch {}
  Read-Host "Appuie sur Entree pour fermer"
  exit 1
}
function Refresh-Path {
  $m = [Environment]::GetEnvironmentVariable("Path", "Machine")
  $u = [Environment]::GetEnvironmentVariable("Path", "User")
  $extra = @("$env:USERPROFILE\.local\bin", "$env:APPDATA\npm") -join ";"
  $env:Path = "$m;$u;$extra"
}
function Get-FreeGB {
  try { return [math]::Round((Get-PSDrive -Name $env:SystemDrive.TrimEnd(':')).Free / 1GB, 1) } catch { return -1 }
}
function Test-Ollama {
  try { Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/tags" -TimeoutSec 4 | Out-Null; return $true } catch { return $false }
}
function Get-NodeMajor {
  try {
    $c = Get-Command node -ErrorAction SilentlyContinue
    if (-not $c) { return 0 }
    $v = (& node --version) -replace '^v', ''
    if (-not $v) { return 0 }
    return [int]($v.Split('.')[0])
  } catch { return 0 }
}

# ---------- Verification des droits ----------
$ident = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($ident)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Say "Ce script doit etre lance dans un PowerShell ouvert en administrateur." Red
  Say "Clic droit sur Demarrer > Terminal (administrateur), puis colle la commande." Yellow
  return
}

Step "1/9 Controles prealables (avant toute modification)"
$os = Get-CimInstance Win32_OperatingSystem
Say "Systeme : $($os.Caption) $($os.Version) ($($env:PROCESSOR_ARCHITECTURE))"
if (-not [Environment]::Is64BitOperatingSystem) { Stop-Here "Windows 64 bits requis." }

$ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)
Say "Memoire vive : $ramGB Go"
if ($ramGB -lt 30) { Stop-Here "32 Go de RAM requis pour Qwen3.6-35B-A3B avec le contexte de l'agent (detecte : $ramGB Go)." }

$gpus = ""
try { $gpus = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join ", "; Say "Carte graphique : $gpus" } catch {}
if ($gpus -notmatch "NVIDIA") { Say "ATTENTION : aucune carte NVIDIA detectee ; le modele sera tres lent." Yellow }

$freeGB = Get-FreeGB
Say "Espace libre sur $env:SystemDrive : $freeGB Go"
if ($freeGB -lt 0) { Say "Impossible de lire l'espace disque ; verification ignoree." Yellow }
elseif ($freeGB -lt 30) { Say "ATTENTION : moins de 30 Go libres. Le script tentera de supprimer l'ancien modele qwen3-coder:30b (environ 19 Go) avant le telechargement." Yellow }

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Stop-Here "winget est introuvable. Mets a jour App Installer depuis le Microsoft Store puis relance." }

foreach ($h in @("registry.npmjs.org", "pypi.org", "files.pythonhosted.org", "registry.ollama.ai", "nodejs.org", "github.com")) {
  $net = Test-NetConnection -ComputerName $h -Port 443 -InformationLevel Quiet -WarningAction SilentlyContinue
  Say "Reseau $h:443 : $(if ($net) { 'OK' } else { 'INJOIGNABLE' })"
  if (-not $net) { Stop-Here "Connexion impossible a $h:443. Verifie Internet, le pare-feu ou le DNS puis relance." }
}

$busy = @()
foreach ($p in @(8000, 18000, 18001, 3001)) {
  $c = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue
  if ($c) { $busy += $p }
}
if ($busy.Count -gt 0) { Stop-Here "Les ports $($busy -join ', ') sont deja utilises. Ferme le programme qui les occupe (ou redemarre le PC) puis relance." }
Say "Ports 8000, 18000, 18001, 3001 : libres."

Step "2/9 Point de restauration Windows"
try {
  Enable-ComputerRestore -Drive "C:\" -ErrorAction SilentlyContinue
  Checkpoint-Computer -Description "Avant installation agent IA local v3" -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
  Say "Point de restauration cree." Green
} catch { Say "Point de restauration non cree (protection systeme inactive). On continue." Yellow }

Refresh-Path

Step "3/9 Node.js 24 LTS (version epinglee et verifiee)"
$nodeMajor = Get-NodeMajor
if ($nodeMajor -lt 24) {
  Say "Node.js absent ou trop ancien (trouve : $nodeMajor). Installation de Node.js 24.24.0 LTS depuis le paquet officiel..."
  $nodeMsi = "$env:TEMP\node-v24.24.0-x64.msi"
  $nodeUrl = "https://nodejs.org/dist/v24.24.0/node-v24.24.0-x64.msi"
  $nodeSha = "50f26ad6f4edf20c2e85800d344addc9c8173b174c2920cb926d4514282622c6"
  $nodeInstalled = $false
  for ($try = 1; $try -le 2 -and -not $nodeInstalled; $try++) {
    try { Invoke-WebRequest -Uri $nodeUrl -OutFile $nodeMsi -UseBasicParsing -TimeoutSec 300 } catch { Say "Telechargement Node.js echoue (essai $try) : $($_.Exception.Message)" Yellow; Start-Sleep -Seconds 3; continue }
    $hash = (Get-FileHash -Path $nodeMsi -Algorithm SHA256).Hash.ToLower()
    if ($hash -ne $nodeSha) { Say "Empreinte SHA256 incorrecte (essai $try) ; fichier refuse." Yellow; Remove-Item $nodeMsi -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 3; continue }
    Unblock-File -Path $nodeMsi -ErrorAction SilentlyContinue
    $msiArg = '"' + $nodeMsi + '"'
    try {
      $proc = Start-Process -FilePath "msiexec.exe" -ArgumentList @("/i", $msiArg, "/qn", "/norestart") -Wait -PassThru
      if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010) { $nodeInstalled = $true } else { Say "msiexec code de sortie $($proc.ExitCode)" Yellow }
    } catch { Say "msiexec a echoue : $($_.Exception.Message)" Yellow }
  }
  Refresh-Path
  $nodeMajor = Get-NodeMajor
  if ($nodeMajor -lt 24) {
    foreach ($cand in @("$env:ProgramFiles\nodejs\node.exe", "$env:LOCALAPPDATA\Programs\nodejs\node.exe")) {
      if (Test-Path $cand) {
        $vv = (& $cand --version) -replace '^v', ''
        if ([int]($vv.Split('.')[0]) -ge 24) { $env:Path = "$(Split-Path $cand);$env:Path"; $nodeMajor = [int]($vv.Split('.')[0]); break }
      }
    }
  }
  if ($nodeMajor -lt 24) {
    Say "Paquet officiel non concluant ; tentative de secours avec winget..." Yellow
    winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements
    Refresh-Path
    $nodeMajor = Get-NodeMajor
  }
}
if ($nodeMajor -lt 24) { Stop-Here "Node.js 24+ n'est toujours pas actif. Redemarre le PC, rouvre PowerShell administrateur et relance ce script." }
$npmCmd = (Get-Command npm.cmd -ErrorAction SilentlyContinue).Source
if (-not $npmCmd) { $npmCmd = (Get-Command npm -ErrorAction SilentlyContinue).Source }
if (-not $npmCmd) { Stop-Here "npm est introuvable apres l'installation de Node.js." }
Say "Node.js $(node --version), npm $(& $npmCmd --version)" Green

Step "4/9 uv (lanceur du serveur d'agent)"
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
  Say "Installation de uv..."
  winget install --id astral-sh.uv -e --accept-package-agreements --accept-source-agreements
  Refresh-Path
}
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) { Stop-Here "uv introuvable apres installation." }
$uvDir = Split-Path (Get-Command uv).Source
if ($env:Path -notlike "*$uvDir*") { $env:Path = "$uvDir;$env:Path" }
Say "uv $(uv --version) - uvx $(uvx --version)" Green

Step "5/9 OpenHands Agent Canvas 1.55.0 (Windows natif, sans Docker)"
$acPkg = "@openhands/agent-canvas@1.55.0"
& $npmCmd install -g $acPkg
if ($LASTEXITCODE -ne 0) {
  Say "Premier essai npm en echec ; nouvelle tentative dans 5 secondes..." Yellow
  Start-Sleep -Seconds 5
  & $npmCmd cache verify | Out-Null
  & $npmCmd install -g $acPkg
}
if ($LASTEXITCODE -ne 0) { Stop-Here "npm n'a pas pu installer $acPkg. Regarde les lignes ci-dessus." }
Refresh-Path
$ac = Get-Command agent-canvas.cmd -ErrorAction SilentlyContinue
if (-not $ac) {
  $alt = "$env:APPDATA\npm\agent-canvas.cmd"
  if (Test-Path $alt) { $env:Path = "$env:APPDATA\npm;$env:Path"; $ac = Get-Command agent-canvas.cmd -ErrorAction SilentlyContinue }
}
if (-not $ac) { $ac = Get-Command agent-canvas -ErrorAction SilentlyContinue }
if (-not $ac) { Stop-Here "agent-canvas est introuvable dans le PATH apres installation." }
$acPath = $ac.Source
Say "Agent Canvas installe : $acPath" Green
Say "Version : $(& $acPath --version 2>&1 | Out-String)"

Step "6/9 Ollama et reglages memoire"
if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) {
  Say "Installation d'Ollama..."
  winget install --id Ollama.Ollama -e --accept-package-agreements --accept-source-agreements
  Refresh-Path
}
if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) { Stop-Here "Ollama introuvable apres installation." }
$ovRaw = (ollama --version 2>&1 | Out-String)
Say "Ollama : $($ovRaw.Trim())"
$ov = [regex]::Match($ovRaw, '(\d+\.\d+\.\d+)').Value
if (-not $ov -or ([version]$ov -lt [version]"0.40.11")) {
  Say "Mise a jour d'Ollama via winget..."
  winget upgrade --id Ollama.Ollama -e --accept-package-agreements --accept-source-agreements
  Refresh-Path
}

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
Say "Variables Ollama enregistrees pour l'utilisateur (contexte 32768, cache KV q4_0, parallelisme 1)."

# Redemarrer Ollama pour que les variables s'appliquent vraiment au processus serveur.
Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like "ollama*" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 3
$ollamaExe = (Get-Command ollama).Source
Start-Process -FilePath $ollamaExe -ArgumentList "serve" -WindowStyle Hidden
$ready = $false
for ($i = 0; $i -lt 30; $i++) { if (Test-Ollama) { $ready = $true; break }; Start-Sleep -Seconds 2 }
if (-not $ready) { Stop-Here "Le serveur Ollama ne repond pas sur 127.0.0.1:11434. Ouvre l'application Ollama puis relance ce script." }
Say "Serveur Ollama operationnel avec les nouveaux reglages." Green

Step "7/9 Telechargement du modele principal qwen3.6:35b (environ 23 Go, long)"
$freeBeforePull = Get-FreeGB
if ($freeBeforePull -lt 30) {
  $modelsNow = (ollama list | Out-String)
  if ($modelsNow -match "qwen3-coder:30b") {
    Say "Suppression de l'ancien modele qwen3-coder:30b, devenu inutile, pour liberer environ 19 Go..." Yellow
    ollama rm qwen3-coder:30b
    Start-Sleep -Seconds 2
    $freeBeforePull = Get-FreeGB
    Say "Espace libre apres nettoyage : $freeBeforePull Go"
  }
}
if ($freeBeforePull -ge 0 -and $freeBeforePull -lt 28) { Stop-Here "Espace insuffisant : $freeBeforePull Go libres, il en faut au moins 28 pour Qwen3.6-35B-A3B." }

ollama pull qwen3.6:35b
if ($LASTEXITCODE -ne 0) { Say "Echec du telechargement ; reprise dans 5 secondes..." Yellow; Start-Sleep -Seconds 5; ollama pull qwen3.6:35b }
if ($LASTEXITCODE -ne 0) { Stop-Here "Le telechargement de qwen3.6:35b a echoue. Relance le script : Ollama reprend les couches deja telechargees." }
$list1 = (ollama list | Out-String)
if ($list1 -notmatch "qwen3\.6") { Stop-Here "qwen3.6:35b n'apparait pas dans 'ollama list'." }
Say "qwen3.6:35b telecharge." Green

$freeAfter = Get-FreeGB
if ($freeAfter -ge 9) {
  Say "Espace restant : $freeAfter Go. Telechargement du modele de secours rapide qwen3.5:9b (environ 7 Go)..."
  ollama pull qwen3.5:9b
  if ($LASTEXITCODE -ne 0) { Say "qwen3.5:9b non telecharge, sans gravite : le modele principal est installe." Yellow }
} else {
  Say "Espace restant : $freeAfter Go. Modele de secours qwen3.5:9b ignore pour proteger le disque." Yellow
}
ollama list

Step "8/9 Test reel du modele par l'API OpenAI-compatible"
$payload = @{
  model = "qwen3.6:35b"
  messages = @(@{ role = "user"; content = "Reponds uniquement par le mot OK." })
  stream = $false
  max_tokens = 1024
} | ConvertTo-Json -Depth 6
$reply = $null
try { $reply = Invoke-RestMethod -Uri "http://127.0.0.1:11434/v1/chat/completions" -Method Post -ContentType "application/json" -Body $payload -TimeoutSec 900 } catch { Say "Erreur lors du test : $($_.Exception.Message)" Yellow }
if ($reply -and $reply.choices -and $reply.choices[0].message) {
  $txt = [string]$reply.choices[0].message.content
  Say "Reponse du modele : $($txt.Trim())" Green
} else { Stop-Here "Le modele n'a pas repondu correctement au test. Le premier chargement peut etre long ; verifie avec 'ollama ps' puis relance le script." }
try {
  $psInfo = Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/ps" -TimeoutSec 5
  foreach ($m in $psInfo.models) { Say "Modele charge : $($m.name) - VRAM $([math]::Round($m.size_vram/1GB,1)) Go / total $([math]::Round($m.size/1GB,1)) Go - contexte $($m.context_length)" }
} catch {}

Step "9/9 Raccourci, premier demarrage d'Agent Canvas et ouverture du navigateur"
$workDir = "$env:USERPROFILE\IA_SOCIAL"
$agentDir = "$workDir\agent"
New-Item -ItemType Directory -Force -Path $agentDir | Out-Null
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
cd /d "$workDir"
call agent-canvas
pause
"@
Set-Content -Path "$agentDir\Demarrer_Agent_IA.cmd" -Value $cmd -Encoding ASCII
try {
  $ws = New-Object -ComObject WScript.Shell
  $lnk = $ws.CreateShortcut("$env:USERPROFILE\Desktop\Agent IA local.lnk")
  $lnk.TargetPath = "$agentDir\Demarrer_Agent_IA.cmd"
  $lnk.WorkingDirectory = $workDir
  $lnk.Description = "Agent IA local - OpenHands Agent Canvas + Qwen3.6-35B-A3B"
  $lnk.Save()
  Say "Raccourci cree sur le Bureau : Agent IA local" Green
} catch { Say "Raccourci Bureau non cree ; utilise $agentDir\Demarrer_Agent_IA.cmd" Yellow }

Say "Premier demarrage d'Agent Canvas : telechargement des composants Python via uvx (plusieurs minutes)."
$canvasProc = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList "/k", "agent-canvas" -WorkingDirectory $workDir -PassThru
$up = $false
for ($i = 0; $i -lt 300; $i++) {
  Start-Sleep -Seconds 2
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:8000/" -UseBasicParsing -TimeoutSec 3
    if ($r.StatusCode -eq 200) { $up = $true; break }
  } catch {}
}
if ($up) {
  Say "Agent Canvas repond sur http://localhost:8000" Green
  Start-Process "http://localhost:8000"
} else {
  Say "Agent Canvas n'a pas encore repondu (le premier telechargement peut etre long). Regarde la fenetre noire 'agent-canvas' : si elle affiche une erreur reseau, relance simplement le raccourci." Yellow
}

Say ""
Say "INSTALLATION TERMINEE." Green
Say "Journal : $log"
Say "Au premier ecran d'Agent Canvas : choisis OpenHands, laisse le backend local, puis Settings > LLM > onglet Advanced :"
Say "  Model : openai/qwen3.6:35b"
Say "  Base URL : http://localhost:11434/v1"
Say "  API key : local-llm"
Say "Ensuite ouvre le dossier de travail $workDir et ecris ta demande."
try { Stop-Transcript | Out-Null } catch {}
Read-Host "Appuie sur Entree pour fermer"
