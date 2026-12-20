$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$racine = "C:\IA_SOCIAL"
$extraction = Join-Path $racine "ComfyUI_windows_portable"
$main = Join-Path $extraction "ComfyUI\main.py"
$pythonComfy = Join-Path $extraction "python_embeded\python.exe"
$archive = Join-Path $racine "_telechargements\ComfyUI_windows_portable_nvidia.7z"
$urlArchive = "https://github.com/Comfy-Org/ComfyUI/releases/download/v0.49.0/ComfyUI_windows_portable_nvidia.7z"
$shaArchive = "e9b0c0ca2cb171082f814489e106e377aaa20034aa3a9acb3ffd32667e95405d"
$urlModele = "https://huggingface.co/Comfy-Org/Flux-1-Schnell/resolve/main/flux1-schnell-fp8.safetensors"
$tailleModeleMin = 16000000000

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw "Ouvre PowerShell en administrateur puis relance la commande." }
$usine = Get-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue
if ($usine) { Stop-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue; Write-Host "Usine mise en pause pendant l installation." }
$libreGo = [math]::Round((Get-PSDrive C).Free / 1GB, 1)
if ($libreGo -lt 28) { throw ("Il faut au moins 28 Go libres sur C:, actuellement " + $libreGo + " Go. Rien n a ete telecharge.") }
New-Item -ItemType Directory -Force -Path $racine, (Join-Path $racine "_telechargements"), (Join-Path $racine "logs"), (Join-Path $racine "bin") | Out-Null

if (-not (Test-Path -LiteralPath $main)) {
    $sept = Join-Path $racine "bin\7zr.exe"
    if (-not (Test-Path -LiteralPath $sept)) {
        Write-Host "[1/6] Telechargement du petit extracteur 7zr officiel..."
        & curl.exe -L --fail --silent --show-error --output $sept "https://www.7-zip.org/a/7zr.exe"
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $sept)) { throw "Telechargement de 7zr impossible." }
    }
    $archiveOk = $false
    if (Test-Path -LiteralPath $archive) {
        $h = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
        $archiveOk = ($h -eq $shaArchive)
    }
    if (-not $archiveOk) {
        Write-Host "[2/6] Telechargement ComfyUI portable Nvidia : 2,1 Go. Ne ferme pas cette fenetre..."
        & curl.exe -L --fail --retry 8 --retry-delay 5 --continue-at - --output $archive $urlArchive
        if ($LASTEXITCODE -ne 0) { throw "Telechargement ComfyUI interrompu. Relance la meme commande pour reprendre." }
        $h = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($h -ne $shaArchive) { throw "Empreinte SHA-256 de ComfyUI incorrecte. Archive non executee." }
    }
    Write-Host "[3/6] Extraction de ComfyUI portable..."
    & $sept x $archive ("-o" + $racine) -y | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Extraction 7z de ComfyUI impossible." }
} else { Write-Host "[1-3/6] ComfyUI portable deja present." }

if (-not (Test-Path -LiteralPath $main)) { throw "main.py introuvable apres extraction : $main" }
if (-not (Test-Path -LiteralPath $pythonComfy)) { throw "Python embarque introuvable : $pythonComfy" }
$dossierModeles = Join-Path $extraction "ComfyUI\models\checkpoints"
New-Item -ItemType Directory -Force -Path $dossierModeles | Out-Null
$modele = Join-Path $dossierModeles "flux1-schnell-fp8.safetensors"
$modeleOk = (Test-Path -LiteralPath $modele) -and ((Get-Item -LiteralPath $modele).Length -ge $tailleModeleMin)
if (-not $modeleOk) {
    Write-Host "[4/6] Telechargement du modele FLUX Schnell fp8 : 17,2 Go. C est l etape la plus longue..."
    & curl.exe -L --fail --retry 8 --retry-delay 5 --continue-at - --output $modele $urlModele
    if ($LASTEXITCODE -ne 0) { throw "Telechargement du modele interrompu. Relance la meme commande pour reprendre." }
} else { Write-Host "[4/6] Modele FLUX Schnell deja present." }
if ((Get-Item -LiteralPath $modele).Length -lt $tailleModeleMin) { throw "Le fichier du modele est incomplet : $modele" }

$lanceur = Join-Path $racine "Lancer_ComfyUI.ps1"
$contenuLanceur = @'
$ErrorActionPreference = "Continue"
Set-Location -LiteralPath "C:\IA_SOCIAL\ComfyUI_windows_portable"
& "C:\IA_SOCIAL\ComfyUI_windows_portable\python_embeded\python.exe" -s "C:\IA_SOCIAL\ComfyUI_windows_portable\ComfyUI\main.py" --listen 127.0.0.1 --port 8188 --disable-auto-launch --lowvram --reserve-vram 1 *>> "C:\IA_SOCIAL\logs\comfyui.log"
'@
Set-Content -LiteralPath $lanceur -Value $contenuLanceur -Encoding UTF8
Write-Host "[5/6] Demarrage automatique de ComfyUI avec la session Windows..."
$identite = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$argument = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $lanceur + '"'
$action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument $argument -WorkingDirectory $extraction
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $identite
$principal = New-ScheduledTaskPrincipal -UserId $identite -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -RestartCount 99 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName "ComfyUILocal" -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description "Serveur local ComfyUI et FLUX Schnell pour l usine video." -Force | Out-Null
Start-ScheduledTask -TaskName "ComfyUILocal"
$pret = $false
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 5
    try { $r = Invoke-WebRequest -Uri "http://127.0.0.1:8188/system_stats" -UseBasicParsing -TimeoutSec 5; if ($r.StatusCode -eq 200) { $pret = $true; break } } catch { }
}
if (-not $pret) { throw "ComfyUI n a pas encore repondu. Ouvre C:\IA_SOCIAL\logs\comfyui.log et envoie une capture." }
Write-Host "[6/6] ComfyUI repond. Essai manuel d UN SEUL episode Feru, sans publier..."
$pyUsine = Join-Path $racine "venv-usine\Scripts\python.exe"
$config = Join-Path $racine "usine-video-kit\config\config.json"
Set-Location -LiteralPath (Join-Path $racine "usine-video-kit")
& $pyUsine -m usine --config $config produire --compte FeruHistoire --lot 1
if ($LASTEXITCODE -ne 0) { throw "ComfyUI est installe mais l essai video a echoue. Envoie la capture des dernieres lignes." }
Write-Host ""
Write-Host "Termine : ComfyUI tourne et redemarrera a chaque session. L usine reste en pause jusqu au controle visuel de cet episode test."
