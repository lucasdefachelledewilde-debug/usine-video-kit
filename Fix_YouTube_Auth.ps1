$ErrorActionPreference = "Stop"
$kit = "C:\IA_SOCIAL\usine-video-kit"
$cfg = Join-Path $kit "config"
$f = Join-Path $cfg "secrets.json"
$mod = Join-Path $cfg "secrets.example.json"
Set-Location -LiteralPath $kit

Write-Host "[1/4] Arret des services en double..."
Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object { $_.CommandLine -like '*planifier*' } | ForEach-Object { & taskkill.exe /PID $_.ProcessId /T /F | Out-Null }
Stop-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2

Write-Host "[2/4] Identifiants OAuth Google..."
if (-not (Test-Path -LiteralPath $kit)) { throw "Dossier de l usine introuvable : $kit" }
if (-not (Test-Path -LiteralPath $cfg)) { throw "Dossier config introuvable : $cfg" }
if (-not (Test-Path -LiteralPath $f)) {
    if (-not (Test-Path -LiteralPath $mod)) { throw "secrets.example.json absent" }
    Copy-Item -LiteralPath $mod -Destination $f
}
$s = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json
if ($null -eq $s) { $s = New-Object psobject }
$id = Read-Host "Colle le Client ID Google"
$sec = Read-Host "Colle le Client secret Google"
$s | Add-Member -NotePropertyName YOUTUBE_CLIENT_ID -NotePropertyValue $id.Trim() -Force
$s | Add-Member -NotePropertyName YOUTUBE_CLIENT_SECRET -NotePropertyValue $sec.Trim() -Force
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 6), $utf8)

$port = "http://localhost:8765"
$scope = "https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube"
foreach ($compte in @("FeruHistoire","LaboMental")) {
    Write-Host ("[3/4] Autorisation YouTube pour " + $compte)
    $v = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 64 | ForEach-Object {[char]$_})
    $sha = [Security.Cryptography.SHA256]::Create()
    $c = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($v))).Replace('+','-').Replace('/','_').Replace('=','')
    $url = "https://accounts.google.com/o/oauth2/v2/auth?client_id=" + $id.Trim() + "&redirect_uri=" + $port + "&response_type=code&scope=" + [uri]::EscapeDataString($scope) + "&access_type=offline&prompt=consent&code_challenge=" + $c + "&code_challenge_method=S256"
    Start-Process $url
    Write-Host "Choisis le bon compte Google, accepte tout, puis copie l adresse de la page qui ne charge pas."
    $retour = Read-Host "Colle ici cette adresse complete"
    $code = [regex]::Match($retour, "code=([^&]+)").Groups[1].Value
    if (-not $code) { throw "Aucun code trouve dans l adresse collee." }
    $body = @{ code = $code; client_id = $id.Trim(); client_secret = $sec.Trim(); redirect_uri = $port; grant_type = "authorization_code"; code_verifier = $v }
    $r = Invoke-RestMethod -Method Post -Uri "https://oauth2.googleapis.com/token" -Body $body
    $ch = Invoke-RestMethod -Uri "https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true" -Headers @{ Authorization = "Bearer " + $r.access_token }
    Write-Host ("Chaine autorisee : " + $ch.items[0].snippet.title)
    $s | Add-Member -NotePropertyName ("YOUTUBE_REFRESH_TOKEN_" + $compte) -NotePropertyValue $r.refresh_token -Force
    [IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 6), $utf8)
}

Write-Host "[4/4] Redemarrage du service..."
if (-not (Get-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue)) { throw "Tache UsineVideoLocale absente" }
Start-ScheduledTask -TaskName "UsineVideoLocale"
Start-Sleep -Seconds 5
Get-ScheduledTask -TaskName "UsineVideoLocale" | Select-Object TaskName,State
Write-Host "Termine : les deux jetons YouTube sont enregistres."
