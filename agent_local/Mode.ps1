param([ValidateSet("auto","jeu","montage","usine")][string]$Mode = "jeu")
$p = "C:\IA_SOCIAL\agent\mode.json"
$utf8 = New-Object System.Text.UTF8Encoding($false)
New-Item -ItemType Directory -Force -Path (Split-Path $p) | Out-Null
$stamp = [int][double]::Parse((Get-Date -UFormat %s))
$contenu = '{"mode":"' + $Mode + '","raison":"bascule manuelle","maj":' + $stamp + '}'
[IO.File]::WriteAllText($p, $contenu, $utf8)
Write-Host ("Mode machine : " + $Mode)
if ($Mode -eq "jeu" -or $Mode -eq "montage") { Stop-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue; Write-Host "Usine en pause." }
else { Start-ScheduledTask -TaskName "UsineVideoLocale" -ErrorAction SilentlyContinue; Write-Host "Usine relancee." }