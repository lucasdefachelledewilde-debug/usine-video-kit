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

$ck = (Read-Host "Client Key TikTok bac a sable, Entree = sbawdwt00hbqyx2d86").Trim()
if (-not $ck) { $ck = "sbawdwt00hbqyx2d86" }
Write-Host ("  Cle utilisee : " + $ck)
$cs = (Read-Host "Client Secret TikTok bac a sable, Entree = valeur enregistree").Trim()
if (-not $cs) { $cs = "5ltEAo3AFWRlg7Cj3sIloNucsaGOe1Wm" }

foreach ($compte in @("FeruHistoire", "LaboMental")) {
    Write-Host ("[3/5] Autorisation TikTok pour " + $compte)
    $etat = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 16 | ForEach-Object {[char]$_})
    $verif = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 64 | ForEach-Object {[char]$_})
    $sha = [Security.Cryptography.SHA256]::Create()
    $chal = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verif))).Replace('+','-').Replace('/','_').Replace('=','')
    $url = "https://www.tiktok.com/v2/auth/authorize/?client_key=" + $ck + "&scope=" + [uri]::EscapeDataString($scope) + "&response_type=code&redirect_uri=" + [uri]::EscapeDataString($redirect) + "&state=" + $etat + "&code_challenge=" + $chal + "&code_challenge_method=S256"
    Write-Host "  Adresse envoyee a TikTok :"
    Write-Host ("  " + $url)
    Start-Process $url
    Write-Host "Connecte-toi au bon compte TikTok, clique Autoriser, puis copie l adresse complete de la page d arrivee (meme si elle affiche une erreur)."
    $retour = (Read-Host "Colle ici cette adresse complete").Trim()
    if (-not $retour) { Write-Host "  Rien n a ete colle : compte ignore."; continue }
    $err = [regex]::Match($retour, "error=([^&]+)")
    if ($err.Success) { Write-Host ("  TikTok a renvoye une erreur : " + [uri]::UnescapeDataString($err.Groups[1].Value)); continue }
    $m = [regex]::Match($retour, "code=([^&]+)")
    if (-not $m.Success) { Write-Host "  Aucun code dans l adresse collee : compte ignore."; continue }
    $code = [uri]::UnescapeDataString($m.Groups[1].Value)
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
Write-Host "Termine : identifiants TikTok traites."
