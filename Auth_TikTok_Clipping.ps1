$ErrorActionPreference = "Stop"
$kit = "C:\IA_SOCIAL\clipping-auto\usine-video-kit"
$f = Join-Path $kit "config\secrets.json"
$api = "https://open.tiktokapis.com"
$redirect = "https://lucasdefachelledewilde-debug.github.io/usine-video-kit/"
$scope = "user.info.basic,video.publish,video.upload"
$compte = "clipsgaming"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Write-Host "AUTORISATION TIKTOK CLIPPING - compte @gaming.clips_fr uniquement"
if (-not (Test-Path -LiteralPath $f)) { throw "secrets.json introuvable dans le kit clipping" }
$s = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json
$utf8 = New-Object System.Text.UTF8Encoding($false)
$ck = [string]$s.TIKTOK_CLIENT_KEY
$cs = [string]$s.TIKTOK_CLIENT_SECRET
if (-not $ck -or -not $cs) { throw "Identifiants TIKTOK_CLIENT_KEY/SECRET absents" }
$etat = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 16 | ForEach-Object {[char]$_})
$verif = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 64 | ForEach-Object {[char]$_})
$sha = [Security.Cryptography.SHA256]::Create()
$chal = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verif))).Replace('+','-').Replace('/','_').Replace('=','')
$url = "https://www.tiktok.com/v2/auth/authorize/?client_key=" + $ck + "&scope=" + [uri]::EscapeDataString($scope) + "&response_type=code&redirect_uri=" + [uri]::EscapeDataString($redirect) + "&state=" + $etat + "&code_challenge=" + $chal + "&code_challenge_method=S256"
Set-Clipboard -Value "en attente"
Start-Process $url
Write-Host "1. Dans la page TikTok, verifie que le compte affiche est bien le compte de clipping (PAS Feru, PAS Le Labo)."
Write-Host "2. Clique Autoriser. La page de retour peut afficher une erreur : c est normal."
Write-Host "3. Dans la barre d adresse fais Ctrl+L puis Ctrl+C. Je lis le code tout seul (5 minutes maximum)."
$fin = (Get-Date).AddSeconds(300)
$code = $null
$motif = $null
while ((Get-Date) -lt $fin) {
    $c = Get-Clipboard -Raw -ErrorAction SilentlyContinue
    if ($c -and ($c -match ("state=" + $etat))) {
        $m = [regex]::Match($c, "error=([^&]+)")
        if ($m.Success) { $motif = "TikTok a refuse : " + [uri]::UnescapeDataString($m.Groups[1].Value); break }
        $m = [regex]::Match($c, "code=([^&]+)")
        if ($m.Success) { $code = [uri]::UnescapeDataString($m.Groups[1].Value); break }
    }
    Start-Sleep -Milliseconds 800
}
if (-not $code) { if ($motif) { throw $motif } else { throw "Delai depasse : aucun code detecte, rien n a ete modifie." } }
$body = @{ client_key = $ck; client_secret = $cs; code = $code; grant_type = "authorization_code"; redirect_uri = $redirect; code_verifier = $verif }
$r = Invoke-RestMethod -Method Post -Uri ($api + "/v2/oauth/token/") -Body $body -ContentType "application/x-www-form-urlencoded"
if (-not $r.access_token) { throw ("Refus TikTok : " + ($r | ConvertTo-Json -Compress)) }
if (-not $r.refresh_token) { throw "TikTok n a pas renvoye de refresh_token." }
$deja = @([string]$s.TIKTOK_OPEN_ID_FeruHistoire,[string]$s.TIKTOK_OPEN_ID_LaboMental) | Where-Object { $_ }
if ($r.open_id -and ($deja -contains [string]$r.open_id)) { throw "Ce compte est deja Feru ou Le Labo : jeton refuse." }
$handle = ""
try {
    $inf = Invoke-RestMethod -Uri ($api + "/v2/user/info/?fields=display_name,username") -Headers @{ Authorization = "Bearer " + $r.access_token }
    $u = $inf.data.user
    $handle = [string]$u.username
    Write-Host ("Compte autorise : @" + $u.username + " | " + $u.display_name)
    if ($handle -notmatch "gaming") { throw ("Mauvais compte : @" + $handle + ". Jeton refuse et non enregistre.") }
} catch {
    if ($_.Exception.Message -notmatch "did not authorize the scope") { throw }
    Write-Host "TikTok a accorde la publication mais refuse la lecture du profil (scope user.info.basic non accorde). Le jeton est enregistre quand meme ; verification du nom par le compte connecte."
}
Write-Host ("Portees accordees : " + [string]$r.scope)
$s | Add-Member -NotePropertyName ("TIKTOK_REFRESH_TOKEN_" + $compte) -NotePropertyValue $r.refresh_token -Force
$s | Add-Member -NotePropertyName ("TIKTOK_OPEN_ID_" + $compte) -NotePropertyValue $r.open_id -Force
if ($handle) { $s | Add-Member -NotePropertyName ("TIKTOK_HANDLE_" + $compte) -NotePropertyValue $handle -Force }
[IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 8), $utf8)
Write-Host "OK : jeton TikTok du compte de clipping enregistre. Aucun jeton de Feru ni du Labo n a ete modifie."
