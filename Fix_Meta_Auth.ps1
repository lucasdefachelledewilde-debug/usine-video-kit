$ErrorActionPreference = "Stop"
$kit = "C:\IA_SOCIAL\usine-video-kit"
$cfg = Join-Path $kit "config"
$f = Join-Path $cfg "secrets.json"
$mod = Join-Path $cfg "secrets.example.json"
$graph = "https://graph.facebook.com/v21.0"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Set-Location -LiteralPath $kit

Write-Host "[1/5] Arret du service le temps de l ecriture..."
Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object { $_.CommandLine -like '*planifier*' } | ForEach-Object { & taskkill.exe /PID $_.ProcessId /T /F | Out-Null }
Stop-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2

Write-Host "[2/5] Identifiants de l application Meta..."
if (-not (Test-Path -LiteralPath $kit)) { throw "Dossier de l usine introuvable : $kit" }
if (-not (Test-Path -LiteralPath $f)) {
    if (-not (Test-Path -LiteralPath $mod)) { throw "secrets.example.json absent" }
    Copy-Item -LiteralPath $mod -Destination $f
}
$s = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json
if ($null -eq $s) { $s = New-Object psobject }
$utf8 = New-Object System.Text.UTF8Encoding($false)

$id = (Read-Host "App ID Meta (Entree = 2443064316537892)").Trim()
if (-not $id) { $id = "2443064316537892" }
$sec = (Read-Host "Colle la cle secrete de l application").Trim()

Write-Host "[3/5] Jeton utilisateur..."
Write-Host "Dans l explorateur Graph (developers.facebook.com/tools/explorer) : choisis l app, ajoute les permissions, Genere un jeton, puis copie-le."
$saisie = (Read-Host "Colle ici le jeton (ou l adresse complete)").Trim()
$m = [regex]::Match($saisie, "access_token=([^&]+)")
if ($m.Success) { $tok = $m.Groups[1].Value } else { $tok = $saisie }
if (-not $tok) { throw "Aucun jeton fourni." }

$u = $graph + "/oauth/access_token?grant_type=fb_exchange_token&client_id=" + $id + "&client_secret=" + [uri]::EscapeDataString($sec) + "&fb_exchange_token=" + [uri]::EscapeDataString($tok)
$r = Invoke-RestMethod -Uri $u -Method Get
$long = $r.access_token
if (-not $long) { throw "Echange du jeton refuse par Meta." }
$moi = Invoke-RestMethod -Uri ($graph + "/me?fields=id,name&access_token=" + [uri]::EscapeDataString($long)) -Method Get
Write-Host ("Connecte en tant que : " + $moi.name)

Write-Host "[4/5] Pages et comptes Instagram..."
$fld = [uri]::EscapeDataString("id,name,access_token,instagram_business_account{id,username}")
$acc = Invoke-RestMethod -Uri ($graph + "/me/accounts?fields=" + $fld + "&limit=100&access_token=" + [uri]::EscapeDataString($long)) -Method Get
$pages = @($acc.data)
if ($pages.Count -eq 0) { throw "Aucune Page Facebook visible avec ce jeton : verifie la permission pages_show_list." }

$s | Add-Member -NotePropertyName "META_APP_ID" -NotePropertyValue $id -Force
$s | Add-Member -NotePropertyName "META_APP_SECRET" -NotePropertyValue $sec -Force
$s | Add-Member -NotePropertyName "META_USER_TOKEN" -NotePropertyValue $long -Force
$trouves = 0
foreach ($p in $pages) {
    $nom = [string]$p.name
    $compte = $null
    if ($nom -like "*Labo*") { $compte = "LaboMental" } elseif ($nom -like "*istoire*") { $compte = "FeruHistoire" }
    if (-not $compte) { Write-Host ("  Page ignoree : " + $nom); continue }
    $ig = ""
    if ($null -ne $p.instagram_business_account) { $ig = [string]$p.instagram_business_account.id }
    $s | Add-Member -NotePropertyName ("META_ACCESS_TOKEN_" + $compte) -NotePropertyValue ([string]$p.access_token) -Force
    $s | Add-Member -NotePropertyName ("FB_PAGE_ID_" + $compte) -NotePropertyValue ([string]$p.id) -Force
    $s | Add-Member -NotePropertyName ("IG_USER_ID_" + $compte) -NotePropertyValue $ig -Force
    [IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 6), $utf8)
    $trouves = $trouves + 1
    Write-Host ("  Page " + $nom + " -> " + $compte + " | FB_PAGE_ID " + $p.id + " | IG_USER_ID " + $ig)
    if (-not $ig) { Write-Host "    ATTENTION : aucun compte Instagram professionnel relie a cette Page." }
}
if ($trouves -eq 0) { throw "Aucune page reconnue comme FeruHistoire ou LaboMental." }

Write-Host "[5/5] Redemarrage et controle..."
Start-ScheduledTask -TaskName "UsineVideoLocale"
Start-Sleep -Seconds 3
Get-ScheduledTask -TaskName "UsineVideoLocale" | Select-Object TaskName,State | Format-Table -AutoSize | Out-String | Write-Host
& "C:\IA_SOCIAL\venv-usine\Scripts\python.exe" -m usine --config (Join-Path $cfg "config.json") publication-etat
Write-Host "Termine : identifiants Meta enregistres."
