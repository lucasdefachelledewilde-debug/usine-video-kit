# Installer_Usine_Locale.ps1
# Lot 0 : pose des briques 100% gratuites de l'usine video locale (Windows 11 x64).
# Aucun achat, aucun abonnement, aucune cle API.
# Journal : C:\IA_SOCIAL\logs\install_*.log  puis  C:\IA_SOCIAL\logs\diagnostic.txt
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
$root = "C:\IA_SOCIAL"
$logDir = Join-Path $root "logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$log = Join-Path $logDir ("install_" + $stamp + ".log")
try { Start-Transcript -Path $log -Force | Out-Null } catch {}

function Say($m, $c = "Gray") { Write-Host $m -ForegroundColor $c }
function Step($t) { Write-Host ""; Say "=== $t ===" Cyan }
function Refresh-Path {
  $m = [Environment]::GetEnvironmentVariable("Path", "Machine")
  $u = [Environment]::GetEnvironmentVariable("Path", "User")
  $extra = @(
    "$env:USERPROFILE\.local\bin",
    "$env:APPDATA\npm",
    "$env:LOCALAPPDATA\Microsoft\WinGet\Links",
    "$env:ProgramFiles\nodejs",
    "$env:ProgramFiles\Git\cmd",
    "$env:LOCALAPPDATA\Programs\Python\Python312",
    "$env:LOCALAPPDATA\Programs\Ollama"
  ) -join ";"
  $env:Path = "$m;$u;$extra"
}
function Ver($exe, $arg = "--version") {
  try {
    $c = Get-Command $exe -ErrorAction SilentlyContinue
    if (-not $c) { return "ABSENT" }
    $v = (& $c.Source $arg 2>&1 | Select-Object -First 1)
    return ("$($c.Source) :: $v")
  } catch { return "ERREUR" }
}
function Install-Winget($id, $label) {
  Say "Installation de $label ($id)..." Yellow
  try {
    winget install --id $id -e --silent --accept-package-agreements --accept-source-agreements 2>&1 | Out-Host
  } catch { Say "winget a echoue pour $id : $($_.Exception.Message)" Red }
  Refresh-Path
  Start-Sleep -Seconds 2
}

Refresh-Path
$ident = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($ident)
$estAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Step "1/7 Controles de la machine"
$os = Get-CimInstance Win32_OperatingSystem
Say "Systeme : $($os.Caption) $($os.Version) ($($env:PROCESSOR_ARCHITECTURE))"
Say "Droits administrateur : $(if ($estAdmin) { 'oui' } else { 'non (certaines installations iront dans le profil utilisateur)' })"
$ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)
Say "Memoire vive : $ramGB Go"
$gpus = ""
try { $gpus = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join ", "; Say "Carte graphique : $gpus" } catch {}
$freeGB = -1
try { $freeGB = [math]::Round((Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))).Free / 1GB, 1) } catch {}
Say "Espace libre $($env:SystemDrive) : $freeGB Go"

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
  Say "winget est introuvable. Mets a jour 'App Installer' depuis le Microsoft Store puis relance ce script." Red
  try { Stop-Transcript | Out-Null } catch {}
  return
}
foreach ($h in @("registry.npmjs.org", "pypi.org", "ollama.com", "registry.ollama.ai", "huggingface.co", "github.com")) {
  $net = Test-NetConnection -ComputerName $h -Port 443 -InformationLevel Quiet -WarningAction SilentlyContinue
  Say "Reseau $h:443 : $(if ($net) { 'OK' } else { 'INJOIGNABLE' })"
}

Step "2/7 Git, FFmpeg, Python 3.12, Node.js, Ollama"
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Install-Winget "Git.Git" "Git" } else { Say "Git deja la." Green }
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) { Install-Winget "Gyan.FFmpeg" "FFmpeg" } else { Say "FFmpeg deja la." Green }
if (-not (Get-Command python -ErrorAction SilentlyContinue)) { Install-Winget "Python.Python.3.12" "Python 3.12" } else { Say "Python deja la." Green }
$nodeOk = $false
try { $nv = (& node --version 2>$null) -replace '^v', ''; if ($nv -and [int]($nv.Split('.')[0]) -ge 24) { $nodeOk = $true } } catch {}
if (-not $nodeOk) { Install-Winget "OpenJS.NodeJS.LTS" "Node.js LTS 24+" } else { Say "Node.js 24+ deja la." Green }
function Test-Ollama {
  try { Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/tags" -TimeoutSec 3 | Out-Null; return $true } catch { return $false }
}
if (-not (Test-Ollama)) { Install-Winget "Ollama.Ollama" "Ollama" }
for ($i = 0; $i -lt 15 -and -not (Test-Ollama); $i++) { Start-Sleep -Seconds 2 }

Step "3/7 uv (gestionnaire Python) et Piper (voix francaise hors ligne)"
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
  try { Invoke-RestMethod -Uri "https://astral.sh/uv/install.ps1" -UseBasicParsing | Invoke-Expression } catch { Say "Installation uv impossible : $($_.Exception.Message)" Red }
}
Refresh-Path
if (Get-Command uv -ErrorAction SilentlyContinue) {
  Say "uv : $((& uv --version 2>&1 | Select-Object -First 1))" Green
  if (-not (Get-Command piper -ErrorAction SilentlyContinue)) {
    Say "Installation de Piper (voix)..." Yellow
    & uv tool install piper-tts --python 3.12 2>&1 | Out-Host
    if (-not (Get-Command piper -ErrorAction SilentlyContinue)) { & uv tool install piper_tts --python 3.12 2>&1 | Out-Host }
    Refresh-Path
  } else { Say "Piper deja la." Green }
} else { Say "uv absent : l'etape Piper est sautee." Red }

$voixDir = Join-Path $root "voix"
New-Item -ItemType Directory -Force -Path $voixDir | Out-Null
$base = "https://huggingface.co/rhasspy/piper-voices/resolve/main/fr/fr_FR/siwis/medium/fr_FR-siwis-medium"
foreach ($f in @("$base.onnx", "$base.onnx.json")) {
  $dest = Join-Path $voixDir (Split-Path $f -Leaf)
  if (-not (Test-Path $dest)) {
    try { Say "Telechargement $($dest | Split-Path -Leaf)..." Yellow; Invoke-WebRequest -Uri $f -OutFile $dest -UseBasicParsing -TimeoutSec 600 } catch { Say "Echec du telechargement de la voix : $($_.Exception.Message)" Red }
  } else { Say "Voix deja presente : $(Split-Path $dest -Leaf)" Green }
}

Step "4/7 Modele d'ecriture locale (Ollama)"
if (Test-Ollama) {
  $ollama = (Get-Command ollama -ErrorAction SilentlyContinue)
  $ol = if ($ollama) { $ollama.Source } else { "$env:LOCALAPPDATA\Programs\Ollama\ollama.exe" }
  $liste = ""
  try { $liste = (& $ol list 2>&1 | Out-String) } catch {}
  if ($liste -match "qwen3\.5:9b") { Say "Modele qwen3.5:9b deja present." Green }
  else {
    Say "Telechargement du modele qwen3.5:9b (plusieurs Go, laisse tourner)..." Yellow
    try { & $ol pull qwen3.5:9b 2>&1 | Out-Host } catch { Say "Pull du modele a echoue : $($_.Exception.Message)" Red }
  }
  Say "Modeles installes :"; Say $liste
} else { Say "Ollama ne repond pas sur 127.0.0.1:11434. Relance Ollama puis ce script." Red }

Step "5/7 Dossiers de l'usine"
foreach ($d in @("usine", "usine\moteur", "usine\videos", "usine\a_valider", "usine\rapports", "logs")) {
  New-Item -ItemType Directory -Force -Path (Join-Path $root $d) | Out-Null
}

Step "6/7 Diagnostic"
$diag = @()
$diag += "DIAGNOSTIC USINE LOCALE - $stamp"
$diag += "Admin: $estAdmin"
$diag += "RAM: $ramGB Go"
$diag += "GPU: $gpus"
$diag += "Libre: $freeGB Go"
$diag += "git: $(Ver git '--version')"
$diag += "ffmpeg: $(Ver ffmpeg '-version')"
$diag += "python: $(Ver python '--version')"
$diag += "node: $(Ver node '--version')"
$diag += "npm: $(Ver npm '--version')"
$diag += "uv: $(Ver uv '--version')"
$diag += "piper: $(Ver piper '--help')"
$diag += "ollama: $(Ver ollama '--version')"
$diag += "ollama_api: $(Test-Ollama)"
$diag += "voix_siwis: $(Test-Path (Join-Path $voixDir 'fr_FR-siwis-medium.onnx'))"
$diagTxt = Join-Path $logDir "diagnostic.txt"
$diag | Set-Content -Path $diagTxt -Encoding UTF8
Write-Host ""
$diag | ForEach-Object { Write-Host $_ }
Say ""
Say "Diagnostic ecrit dans $diagTxt" Green
Say "Journal complet : $log" Green
try { Stop-Transcript | Out-Null } catch {}
Say ""
Say "Termine. Envoie le fichier diagnostic.txt (ou sa capture) pour l'etape suivante." Cyan
