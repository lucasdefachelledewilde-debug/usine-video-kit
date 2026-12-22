$ErrorActionPreference = "Continue"
$kit = "C:\IA_SOCIAL\usine-video-kit"
$cfg = Join-Path $kit "config"
$f = Join-Path $cfg "secrets.json"
$mod = Join-Path $cfg "secrets.example.json"
$api = "https://open.tiktokapis.com"
$redirect = "https://lucasdefachelledewilde-debug.github.io/usine-video-kit/"
$scope = "user.info.basic,video.publish,video.upload"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Set-Location -LiteralPath $kit

Write-Host "[1/5] Arret du service le temps de l ecriture..."
Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object { $_.CommandLine -like '*planifier*' } | ForEach-Object { & taskkill.exe /PID $_.ProcessId /T /F | Out-Null }
Stop-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2

Write-Host "[2/5] Identifiants de l application TikTok..."
if (-not (Test-Path -LiteralPath $f)) {
    if (-not (Test-Path -LiteralPath $mod)) { throw "secrets.example.json absent" }
    Copy-Item -LiteralPath $mod -Destination $f
}
$s = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json
if ($null -eq $s) { $s = New-Object psobject }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$ck = (Read-Host "Client Key, Entree = sbawdwt00hbqyx2d86").Trim()
if (-not $ck) { $ck = "sbawdwt00hbqyx2d86" }
$cs = (Read-Host "Secret client, Entree = valeur par defaut").Trim()
if (-not $cs) { $cs = "5ltEAo3AFWRlg7Cj3sIloNucsaGOe1Wm" }
Write-Host ("  Cle : " + $ck)

foreach ($compte in @("FeruHistoire", "LaboMental")) {
    Write-Host ("[3/5] Autorisation TikTok pour " + $compte)
    $etat = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 16 | ForEach-Object {[char]$_})
    $verif = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 64 | ForEach-Object {[char]$_})
    $sha = [Security.Cryptography.SHA256]::Create()
    $chal = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verif))).Replace('+','-').Replace('/','_').Replace('=','')
    $url = "https://www.tiktok.com/v2/auth/authorize/?client_key=" + $ck + "&scope=" + [uri]::EscapeDataString($scope) + "&response_type=code&redirect_uri=" + [uri]::EscapeDataString($redirect) + "&state=" + $etat + "&code_challenge=" + $chal + "&code_challenge_method=S256"
    Set-Clipboard -Value "en attente"
    Start-Process $url
    Write-Host "  Connecte-toi, clique Autoriser, puis dans la barre d'adresse fais Ctrl+L puis Ctrl+C."
    Write-Host "  Je detecte l'adresse tout seul (5 minutes maximum), rien a coller."
    $fin = (Get-Date).AddSeconds(300)
    $code = $null
    $motif = $null
    while ((Get-Date) -lt $fin) {
        $c = Get-Clipboard -Raw -ErrorAction SilentlyContinue
        if ($c -and ($c -match "state=" + $etat)) {
            $m = [regex]::Match($c, "error=([^&]+)")
            if ($m.Success) { $motif = "erreur TikTok : " + [uri]::UnescapeDataString($m.Groups[1].Value); break }
            $m = [regex]::Match($c, "code=([^&]+)")
            if ($m.Success) { $code = [uri]::UnescapeDataString($m.Groups[1].Value); break }
        }
        Start-Sleep -Milliseconds 800
        Write-Host "." -NoNewline
    }
    Write-Host ""
    if (-not $code) {
        if ($motif) { Write-Host ("  " + $motif) } else { Write-Host "  Delai depasse : compte ignore." }
        continue
    }
    Write-Host "  Code recupere automatiquement."
    try {
        $body = @{ client_key = $ck; client_secret = $cs; code = $code; grant_type = "authorization_code"; redirect_uri = $redirect; code_verifier = $verif }
        $r = Invoke-RestMethod -Method Post -Uri ($api + "/v2/oauth/token/") -Body $body -ContentType "application/x-www-form-urlencoded"
        if (-not $r.access_token) { Write-Host ("  Refus TikTok : " + ($r | ConvertTo-Json -Compress)); continue }
        $inf = Invoke-RestMethod -Uri ($api + "/v2/user/info/?fields=display_name,username") -Headers @{ Authorization = "Bearer " + $r.access_token }
        $u = $inf.data.user
        Write-Host ("  Compte autorise : @" + $u.username + " | portees : " + $r.scope)
        $s | Add-Member -NotePropertyName ("TIKTOK_REFRESH_TOKEN_" + $compte) -NotePropertyValue $r.refresh_token -Force
        $s | Add-Member -NotePropertyName ("TIKTOK_OPEN_ID_" + $compte) -NotePropertyValue $r.open_id -Force
        $s | Add-Member -NotePropertyName ("TIKTOK_PRIVACY_LEVEL_" + $compte) -NotePropertyValue "SELF_ONLY" -Force
        [IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 6), $utf8)
    } catch {
        Write-Host ("  Echec de l echange : " + $_.Exception.Message)
        if ($_.ErrorDetails.Message) { Write-Host ("  Detail TikTok : " + $_.ErrorDetails.Message) }
    }
}
$s | Add-Member -NotePropertyName "TIKTOK_CLIENT_KEY" -NotePropertyValue $ck -Force
$s | Add-Member -NotePropertyName "TIKTOK_CLIENT_SECRET" -NotePropertyValue $cs -Force
[IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 6), $utf8)

Write-Host "[4/5] Confidentialite provisoire SELF_ONLY..."
$helper = "C:\IA_SOCIAL\maj_tt_confidentialite.py"
$src = @'
import json, sys
chemin = sys.argv[1]
with open(chemin, encoding="utf-8") as fh:
    d = json.load(fh)
d.setdefault("publication", {})["tiktok_confidentialite"] = "SELF_ONLY"
with open(chemin, "w", encoding="utf-8") as fh:
    json.dump(d, fh, ensure_ascii=False, indent=2)
print("tiktok_confidentialite = SELF_ONLY")
'@
Set-Content -LiteralPath $helper -Value $src -Encoding ASCII
& "C:\IA_SOCIAL\venv-usine\Scripts\python.exe" $helper (Join-Path $cfg "config.json")

Write-Host "[5/5] Redemarrage et controle..."
Start-ScheduledTask -TaskName "UsineVideoLocale"
Start-Sleep -Seconds 4
& "C:\IA_SOCIAL\venv-usine\Scripts\python.exe" -m usine --config (Join-Path $cfg "config.json") publication-etat
Write-Host "Termine."
