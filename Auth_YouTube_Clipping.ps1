$ErrorActionPreference = "Stop"
$kit = "C:\IA_SOCIAL\clipping-auto\usine-video-kit"
$f = Join-Path $kit "config\secrets.json"
$compte = "clipsgaming"
Write-Host "AUTORISATION YOUTUBE CLIPPING - choisir la chaine de clipping, PAS Feru ni Le Labo Mental"
if (-not (Test-Path -LiteralPath $f)) { throw "secrets.json introuvable dans le kit clipping" }
$s = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json
$utf8 = New-Object System.Text.UTF8Encoding($false)
$id = [string]$s.YOUTUBE_CLIENT_ID
$sec = [string]$s.YOUTUBE_CLIENT_SECRET
if (-not $id -or -not $sec) { throw "YOUTUBE_CLIENT_ID/SECRET absents" }
$port = "http://localhost:8765"
$scope = "https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube"
$v = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 64 | ForEach-Object {[char]$_})
$etat = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 16 | ForEach-Object {[char]$_})
$sha = [Security.Cryptography.SHA256]::Create()
$c = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($v))).Replace('+','-').Replace('/','_').Replace('=','')
$url = "https://accounts.google.com/o/oauth2/v2/auth?client_id=" + $id + "&redirect_uri=" + $port + "&response_type=code&scope=" + [uri]::EscapeDataString($scope) + "&access_type=offline&prompt=consent&state=" + $etat + "&code_challenge=" + $c + "&code_challenge_method=S256"
Set-Clipboard -Value "en attente"
Start-Process $url
Write-Host "1. Choisis le compte Google qui possede la chaine de clipping. Si seul Feru ou Le Labo apparait, clique Utiliser un autre compte et connecte le bon compte Google."
Write-Host "2. Accepte toutes les autorisations. La page locale ne chargera pas : c est normal."
Write-Host "3. Dans la barre d adresse fais Ctrl+L puis Ctrl+C. Je lis le code tout seul (5 minutes maximum)."
$fin = (Get-Date).AddSeconds(300)
$code = $null
$motif = $null
while ((Get-Date) -lt $fin) {
    $clip = Get-Clipboard -Raw -ErrorAction SilentlyContinue
    if ($clip -and ($clip -match ("state=" + $etat))) {
        $m = [regex]::Match($clip, "error=([^&]+)")
        if ($m.Success) { $motif = "Google a refuse : " + [uri]::UnescapeDataString($m.Groups[1].Value); break }
        $m = [regex]::Match($clip, "code=([^&]+)")
        if ($m.Success) { $code = [uri]::UnescapeDataString($m.Groups[1].Value); break }
    }
    Start-Sleep -Milliseconds 800
}
if (-not $code) { if ($motif) { throw $motif } else { throw "Delai depasse : aucun code detecte, rien n a ete modifie." } }
$body = @{ code = $code; client_id = $id; client_secret = $sec; redirect_uri = $port; grant_type = "authorization_code"; code_verifier = $v }
$r = Invoke-RestMethod -Method Post -Uri "https://oauth2.googleapis.com/token" -Body $body
if (-not $r.refresh_token) { throw "Google n a pas renvoye de refresh_token : relance et accepte toutes les autorisations." }
$ch = Invoke-RestMethod -Uri "https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true" -Headers @{ Authorization = "Bearer " + $r.access_token }
$titre = [string]$ch.items[0].snippet.title
$chid = [string]$ch.items[0].id
Write-Host ("Chaine autorisee : " + $titre + " | " + $chid)
if ($titre -match "(?i)feru|fru|labo|mental") { throw ("Mauvaise chaine : " + $titre + ". Jeton refuse et non enregistre.") }
$s | Add-Member -NotePropertyName ("YOUTUBE_REFRESH_TOKEN_" + $compte) -NotePropertyValue $r.refresh_token -Force
$s | Add-Member -NotePropertyName ("YOUTUBE_CHANNEL_ID_" + $compte) -NotePropertyValue $chid -Force
[IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 8), $utf8)
Write-Host "OK : jeton YouTube de la chaine de clipping enregistre. Aucun jeton de Feru ni du Labo n a ete modifie."
