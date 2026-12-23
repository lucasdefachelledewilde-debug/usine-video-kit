$ErrorActionPreference = "Continue"
$root = "C:\IA_SOCIAL"
$pub  = Join-Path $root "public\v"
$bin  = Join-Path $root "bin"
$logs = Join-Path $root "logs"
$cf   = Join-Path $bin "cloudflared.exe"
$logcf= Join-Path $logs "cloudflared.log"
$cfg  = Join-Path $root "usine-video-kit\config\config.json"
$py   = Join-Path $root "venv-usine\Scripts\python.exe"
$port = 8099
$baseUrl = ""

Write-Host "[1/7] Dossiers et raccourcis..."
New-Item -ItemType Directory -Force -Path $pub, $bin, $logs | Out-Null
foreach ($c in @("FeruHistoire", "LaboMental")) {
    $src = Join-Path $root ($c + "\Videos")
    if (-not (Test-Path -LiteralPath $src)) { throw "Dossier videos introuvable : $src" }
    $lien = Join-Path $pub $c
    if (-not (Test-Path -LiteralPath $lien)) { New-Item -ItemType Junction -Path $lien -Target $src | Out-Null }
}

# Sante : tunnel deja actif et deja enregistre ?
if ((Test-Path -LiteralPath $logcf) -and (Get-Process cloudflared -ErrorAction SilentlyContinue)) {
    $m0 = Select-String -Path $logcf -Pattern "https://[a-z0-9-]+\.trycloudflare\.com" | Select-Object -Last 1
    if ($m0) {
        $u0 = $m0.Matches[0].Value
        try {
            $c0 = Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json
            if ([string]$c0.comptes.FeruHistoire.instagram_url_publique -like ($u0 + "*")) {
                $joignable = $false
                try {
                    $test = Invoke-WebRequest -UseBasicParsing -Uri ($u0 + "/FeruHistoire/") -TimeoutSec 20
                    if ($test.StatusCode -eq 200) { $joignable = $true }
                } catch { }
                if ($joignable) {
                    Write-Host ("Tunnel deja actif et joignable : " + $u0)
                    exit 0
                }
                Write-Host ("Tunnel local present mais adresse publique injoignable (" + $u0 + "), relance...")
            }
        } catch { }
    }
}

Write-Host "[2/7] Arret des anciens processus..."
Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object { $_.CommandLine -like '*http.server*' } | ForEach-Object { & taskkill.exe /PID $_.ProcessId /T /F | Out-Null }
Get-Process cloudflared -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 2
Remove-Item -LiteralPath $logcf -Force -ErrorAction SilentlyContinue

Write-Host "[3/7] Serveur local des videos (port $port)..."
Start-Process -FilePath $py -ArgumentList @("-m", "http.server", "$port", "--bind", "127.0.0.1", "--directory", $pub) -WindowStyle Hidden
$ok = $false
for ($i = 0; $i -lt 15; $i++) {
    Start-Sleep -Seconds 2
    try { $r = Invoke-WebRequest -UseBasicParsing -Uri ("http://127.0.0.1:" + $port + "/") -TimeoutSec 10; if ($r.StatusCode -eq 200) { $ok = $true; break } } catch { }
}
if (-not $ok) { throw "Le serveur local n a pas repondu sur le port $port" }

Write-Host "[4/7] cloudflared..."
if (-not (Test-Path -LiteralPath $cf)) {
    Write-Host "Telechargement de cloudflared (environ 60 Mo, une seule fois)..."
    Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe" -OutFile $cf
}
if (-not (Test-Path -LiteralPath $cf)) { throw "cloudflared absent apres telechargement" }
Start-Process -FilePath $cf -ArgumentList @("tunnel", "--url", ("http://127.0.0.1:" + $port), "--no-autoupdate", "--logfile", $logcf, "--loglevel", "info") -WindowStyle Hidden

Write-Host "[5/7] Attente de l adresse publique..."
for ($i = 0; $i -lt 45; $i++) {
    Start-Sleep -Seconds 2
    if (Test-Path -LiteralPath $logcf) {
        $m = Select-String -Path $logcf -Pattern "https://[a-z0-9-]+\.trycloudflare\.com" | Select-Object -Last 1
        if ($m) { $baseUrl = $m.Matches[0].Value; break }
    }
}
if (-not $baseUrl) { throw "Aucune adresse trycloudflare obtenue : voir $logcf" }
Write-Host ("Adresse publique : " + $baseUrl)

$vue = $false
for ($i = 0; $i -lt 12; $i++) {
    try { $r2 = Invoke-WebRequest -UseBasicParsing -Uri ($baseUrl + "/FeruHistoire/") -TimeoutSec 20; if ($r2.StatusCode -eq 200) { $vue = $true; break } } catch { }
    Start-Sleep -Seconds 3
}
if ($vue) { Write-Host "Adresse publique joignable : OK" } else { Write-Host "ATTENTION : adresse pas encore joignable, on continue quand meme." }

Write-Host "[6/7] Ecriture dans la configuration..."
Copy-Item -LiteralPath $cfg -Destination ($cfg + ".bak") -Force
$helper = Join-Path $root "maj_url_instagram.py"
$src = @'
import json, sys
chemin = sys.argv[1]
base = sys.argv[2].rstrip("/")
with open(chemin, encoding="utf-8") as fh:
    d = json.load(fh)
for nom in ("FeruHistoire", "LaboMental"):
    if nom in d.get("comptes", {}):
        d["comptes"][nom]["instagram_url_publique"] = base + "/" + nom
with open(chemin, "w", encoding="utf-8") as fh:
    json.dump(d, fh, ensure_ascii=False, indent=2)
print("URL Instagram enregistree :", base)
'@
Set-Content -LiteralPath $helper -Value $src -Encoding ASCII
& $py $helper $cfg $baseUrl

Write-Host "[7/7] Redemarrage et controle..."
Stop-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Start-ScheduledTask -TaskName "UsineVideoLocale"
Start-Sleep -Seconds 4
& $py -m usine --config $cfg publication-etat

Write-Host "Creation de la surveillance toutes les 15 minutes..."
& schtasks.exe /Create /TN "UsineTunnelInstagram" /SC MINUTE /MO 15 /TR "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\IA_SOCIAL\Tunnel_Instagram.ps1" /F | Out-Null
Write-Host "Termine : tunnel Instagram actif et surveille."
