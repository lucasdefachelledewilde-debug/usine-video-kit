
# Preparer_Demain.ps1 - installe les outils de montage pro (gratuits) et la surveillance de l usine
# Cree par Twin le 2026-12-22. Aucune action payante, aucun mot de passe.
$ErrorActionPreference = 'Continue'
$base = 'C:\IA_SOCIAL'
$logDir = Join-Path $base 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'preparer_demain.log'
$rapport = Join-Path $logDir 'preparer_demain.json'

function Log($m) {
  $l = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
  Add-Content -LiteralPath $log -Value $l -Encoding UTF8
  Write-Output $l
}

Log '=== PREPARATION OUTILS MONTAGE + SURVEILLANCE ==='
$resultats = @()

$apps = @(
  @{ id = 'Gyan.FFmpeg';               nom = 'FFmpeg' },
  @{ id = 'KDE.Kdenlive';              nom = 'Kdenlive' },
  @{ id = 'Meltytech.Shotcut';         nom = 'Shotcut' },
  @{ id = 'Audacity.Audacity';         nom = 'Audacity' },
  @{ id = 'GIMP.GIMP';                 nom = 'GIMP' },
  @{ id = 'Inkscape.Inkscape';         nom = 'Inkscape' },
  @{ id = 'Krita.Krita';               nom = 'Krita' },
  @{ id = 'BlenderFoundation.Blender'; nom = 'Blender' },
  @{ id = 'HandBrake.HandBrake';       nom = 'HandBrake' },
  @{ id = 'BlackmagicDesign.DaVinciResolve'; nom = 'DaVinci Resolve' }
)

$winget = Get-Command winget -ErrorAction SilentlyContinue
if (-not $winget) {
  Log 'winget absent : installation via msstore impossible, on continue avec ce qui est deja la.'
}

foreach ($a in $apps) {
  if (-not $winget) { break }
  Log ('Installation ' + $a.nom + ' (' + $a.id + ')')
  $out = & winget install --id $a.id -e --silent --accept-package-agreements --accept-source-agreements --disable-interactivity 2>&1
  $code = $LASTEXITCODE
  $tail = ($out | Select-Object -Last 3) -join ' | '
  Log ('  resultat ' + $a.nom + ' : code=' + $code + ' ' + $tail)
  $resultats += [pscustomobject]@{ outil = $a.nom; id = $a.id; code = $code; detail = $tail }
}

# Bibliotheques python audio / sous-titres / montage
$py = Join-Path $base 'venv-usine\Scripts\python.exe'
if (Test-Path -LiteralPath $py) {
  $pipArgs = @('-m','pip','install','--quiet','--upgrade','faster-whisper','opentimelineio','pysubs2','pillow','numpy','soundfile','av','moviepy')
  Log 'Installation des bibliotheques python de montage...'
  $p = & $py @pipArgs 2>&1
  Log ('  pip code=' + $LASTEXITCODE + ' ' + (($p | Select-Object -Last 3) -join ' | '))
  $verif = & $py -c "import faster_whisper, opentimelineio, pysubs2, PIL, numpy; print('LIBS OK')" 2>&1
  Log ('  verification : ' + ($verif -join ' '))
} else {
  Log ('python du venv introuvable : ' + $py)
}

# Verification ffmpeg et NVENC
$ff = $null
foreach ($c in @('ffmpeg', (Join-Path $base 'bin\ffmpeg.exe'))) {
  $cmd = Get-Command $c -ErrorAction SilentlyContinue
  if ($cmd) { $ff = $cmd.Source; break }
}
if ($ff) {
  $v = (& $ff -hide_banner -version 2>&1 | Select-Object -First 1)
  Log ('ffmpeg : ' + $v)
  $enc = (& $ff -hide_banner -encoders 2>&1 | Select-String -Pattern 'nvenc')
  if ($enc) { Log 'NVENC disponible (encodage GPU).' } else { Log 'NVENC non detecte, encodage CPU.' }
} else {
  Log 'ffmpeg introuvable apres installation.'
}

# Surveillance : relance les taches si elles s arretent
$surv = Join-Path $base 'agent\Surveillance.ps1'
$survCode = @'
$ErrorActionPreference = 'SilentlyContinue'
$log = 'C:\IA_SOCIAL\logs\surveillance.log'
function Note($m) { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $m) -Encoding UTF8 }
foreach ($t in @('UsineVideoLocale','UsineAgentDistant')) {
  $task = Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
  if (-not $task) { continue }
  $info = Get-ScheduledTaskInfo -TaskName $t -ErrorAction SilentlyContinue
  $state = (Get-ScheduledTask -TaskName $t).State
  if ($state -ne 'Running' -and $state -ne 'Running, Queued') {
    Note ('relance de ' + $t + ' (etat ' + $state + ')')
    Start-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
  }
}
# ComfyUI : relance si le port 8188 ne repond pas
$up = $false
try { $r = Invoke-WebRequest -Uri 'http://127.0.0.1:8188/system_stats' -TimeoutSec 5 -UseBasicParsing; if ($r.StatusCode -eq 200) { $up = $true } } catch { }
if (-not $up) {
  $candidats = Get-ChildItem -Path 'C:\IA_SOCIAL','C:\Users\lucas' -Filter 'run_nvidia_gpu.bat' -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($candidats) { Note ('relance ComfyUI : ' + $candidats.FullName); Start-Process -FilePath $candidats.FullName -WorkingDirectory $candidats.DirectoryName -WindowStyle Minimized }
  else { Note 'ComfyUI injoignable et lanceur introuvable' }
}
'@
New-Item -ItemType Directory -Force -Path (Split-Path $surv) | Out-Null
Set-Content -LiteralPath $surv -Value $survCode -Encoding UTF8
Log ('surveillance ecrite : ' + $surv)

$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $surv + '"')
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).Date.AddMinutes(5) -RepetitionInterval (New-TimeSpan -Minutes 15) -RepetitionDuration (New-TimeSpan -Days 3650)
Register-ScheduledTask -TaskName 'SurveillanceUsine' -Action $action -Trigger $trigger -Description 'Relance usine, agent et ComfyUI toutes les 15 minutes' -Force | Out-Null
Log 'tache SurveillanceUsine enregistree (toutes les 15 minutes).'

# Empeche la mise en veille pendant les creneaux de production
$power = @('powercfg','/change','standby-timeout-ac','0')
& $power[0] $power[1] $power[2] $power[3] 2>&1 | Out-Null
Log ('veille secteur desactivee : code=' + $LASTEXITCODE)

[pscustomobject]@{
  date = (Get-Date -Format 's')
  outils = $resultats
  ffmpeg = $ff
  surveillance = $surv
  log = $log
} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $rapport -Encoding UTF8
Log ('rapport ecrit : ' + $rapport)
