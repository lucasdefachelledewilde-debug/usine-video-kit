$ErrorActionPreference = "Stop"
$kit = "C:\IA_SOCIAL\clipping-auto\usine-video-kit"
$f = Join-Path $kit "config\secrets.json"
$graph = "https://graph.facebook.com/v21.0"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if (-not (Test-Path -LiteralPath $f)) { throw "secrets.json du kit clipping introuvable : $f" }
$s = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json
if ($null -eq $s) { $s = New-Object psobject }
$utf8 = New-Object System.Text.UTF8Encoding($false)

$id = [string]$s.META_APP_ID
$sec = [string]$s.META_APP_SECRET
if (-not $id -or -not $sec) { throw "META_APP_ID ou META_APP_SECRET absent du kit clipping." }

Write-Host "Application Meta existante detectee. Aucune saisie de cle secrete n est demandee."
Write-Host ""
Write-Host "Ouvre https://developers.facebook.com/tools/explorer"
Write-Host "Choisis l application Meta, puis ajoute ces permissions :"
Write-Host "pages_show_list, pages_read_engagement, pages_manage_posts, instagram_basic, instagram_content_publish, business_management"
Write-Host "Clique Generate Access Token, connecte-toi avec le compte qui administre la Page liee a @gaming.clips.fr, puis copie le jeton."
Write-Host ""
$saisie = (Read-Host "Colle ici le jeton utilisateur Meta (ou l URL complete)").Trim()
$m = [regex]::Match($saisie, "access_token=([^&]+)")
if ($m.Success) { $tok = $m.Groups[1].Value } else { $tok = $saisie }
if (-not $tok) { throw "Aucun jeton fourni." }

Write-Host "[1/4] Echange en jeton longue duree..."
$u = $graph + "/oauth/access_token?grant_type=fb_exchange_token&client_id=" + [uri]::EscapeDataString($id) + "&client_secret=" + [uri]::EscapeDataString($sec) + "&fb_exchange_token=" + [uri]::EscapeDataString($tok)
try { $r = Invoke-RestMethod -Uri $u -Method Get } catch { throw "Meta a refuse l echange du jeton. Genere un nouveau jeton dans Graph Explorer et reessaie." }
$long = [string]$r.access_token
if (-not $long) { throw "Reponse Meta sans access_token." }

try { $moi = Invoke-RestMethod -Uri ($graph + "/me?fields=id,name&access_token=" + [uri]::EscapeDataString($long)) -Method Get } catch { throw "Jeton refuse pour lire le profil. Verifie les permissions et la connexion." }
Write-Host ("Connecte en tant que : " + [string]$moi.name)

Write-Host "[2/4] Recherche des Pages et du compte Instagram professionnel..."
$fld = [uri]::EscapeDataString("id,name,access_token,instagram_business_account{id,username}")
try { $acc = Invoke-RestMethod -Uri ($graph + "/me/accounts?fields=" + $fld + "&limit=100&access_token=" + [uri]::EscapeDataString($long)) -Method Get } catch { throw "Impossible de lire /me/accounts. Permission pages_show_list probablement absente." }
$pages = @($acc.data)
if ($pages.Count -eq 0) { throw "Aucune Page Facebook visible. Le compte connecte doit etre administrateur de la Page liee a @gaming.clips.fr." }

$cibles = @()
foreach ($p in $pages) {
    $ig = ""
    $igNom = ""
    if ($null -ne $p.instagram_business_account) {
        $ig = [string]$p.instagram_business_account.id
        $igNom = [string]$p.instagram_business_account.username
    }
    Write-Host ("  Page : " + [string]$p.name + " | IG : " + $igNom + " | FB_PAGE_ID " + [string]$p.id)
    if ($igNom -match "gaming[.]?clips" -or [string]$p.name -match "gaming|clips") { $cibles += $p }
}
if ($cibles.Count -eq 0) { throw "Aucune Page ne correspond a Gaming clips. Relie @gaming.clips.fr a une Page Facebook dont tu es administrateur, puis relance." }
if ($cibles.Count -gt 1) { throw "Plusieurs Pages correspondent. Aucune ecriture faite : renomme ou distingue la bonne Page puis relance." }

$p = $cibles[0]
$igId = ""
$igNom = ""
if ($null -ne $p.instagram_business_account) {
    $igId = [string]$p.instagram_business_account.id
    $igNom = [string]$p.instagram_business_account.username
}
if (-not $p.access_token -or -not $igId) { throw "Page trouvee mais jeton de Page ou compte Instagram professionnel relie absent. Dans Instagram : Parametres > Compte > Partager sur Facebook, choisis la Page, puis relance." }

Write-Host "[3/4] Enregistrement des identifiants de clipping uniquement..."
$s | Add-Member -NotePropertyName "META_USER_TOKEN_clipsgaming" -NotePropertyValue $long -Force
$s | Add-Member -NotePropertyName "META_ACCESS_TOKEN_clipsgaming" -NotePropertyValue ([string]$p.access_token) -Force
$s | Add-Member -NotePropertyName "FB_PAGE_ID_clipsgaming" -NotePropertyValue ([string]$p.id) -Force
$s | Add-Member -NotePropertyName "IG_USER_ID_clipsgaming" -NotePropertyValue $igId -Force
$s | Add-Member -NotePropertyName "IG_USERNAME_clipsgaming" -NotePropertyValue $igNom -Force
[IO.File]::WriteAllText($f, ($s | ConvertTo-Json -Depth 8), $utf8)

Write-Host "[4/4] Verification..."
Write-Host ("OK : Page " + [string]$p.name + " | Instagram @" + $igNom + " | FB_PAGE_ID " + [string]$p.id + " | IG_USER_ID " + $igId)
Write-Host "Jetons enregistres pour clipsgaming. FeruHistoire et LaboMental ne sont pas modifies."
