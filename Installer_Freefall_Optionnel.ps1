# Installer_Freefall_Optionnel.ps1
# Etape 2 facultative : Freefall v0.3.0 (agent vocal et ecran, MIT) + modele visuel local Qwen3-VL 4B.
# A ne lancer QU'APRES avoir verifie que l'agent principal (OpenHands Agent Canvas) fonctionne.
# PowerShell administrateur.
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
$log = "$env:PUBLIC\freefall_install.log"
try { Start-Transcript -Path $log -Force | Out-Null } catch {}
function Say($m, $c = "Gray") { Write-Host $m -ForegroundColor $c }
function Stop-Here($m) { Say ""; Say "ECHEC : $m" Red; try { Stop-Transcript | Out-Null } catch {}; Read-Host "Appuie sur Entree pour fermer"; exit 1 }

$ident = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($ident)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Say "Lance ce script dans un PowerShell administrateur." Red; return }

Say "=== Freefall v0.3.0 - installation optionnelle ===" Cyan
if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) { Stop-Here "Ollama est introuvable. Installe d'abord l'agent principal avec Installer_Agent_Local_v3.ps1." }

$url = "https://github.com/walidboulanouar/freefall/releases/download/v0.3.0/Freefall-windows-x64.msi"
$sha = "3d8e58fe9de50db96f83176f8855cac56ed002b3a0c885660820832f03c96da9"
$dest = "$env:USERPROFILE\Downloads\Freefall-windows-x64.msi"
New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
Say "Telechargement de Freefall v0.3.0 (environ 30 Mo)..."
try { Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing -TimeoutSec 300 } catch { Stop-Here "Telechargement impossible : $($_.Exception.Message)" }
$hash = (Get-FileHash -Path $dest -Algorithm SHA256).Hash.ToLower()
if ($hash -ne $sha) { Stop-Here "Empreinte SHA256 incorrecte : le fichier telecharge ne correspond pas a la release officielle v0.3.0." }
Say "Empreinte SHA256 verifiee." Green
Unblock-File -Path $dest -ErrorAction SilentlyContinue

Say "Installation silencieuse du MSI..."
$arg = '"' + $dest + '"'
$proc = Start-Process -FilePath "msiexec.exe" -ArgumentList @("/i", $arg, "/qn", "/norestart") -Wait -PassThru
if ($proc.ExitCode -ne 0 -and $proc.ExitCode -ne 3010) { Stop-Here "msiexec a retourne le code $($proc.ExitCode)." }
Say "Freefall installe." Green

Say "Verification ou demarrage d'Ollama..."
$ok = $false
try { Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/tags" -TimeoutSec 4 | Out-Null; $ok = $true } catch {}
if (-not $ok) { Start-Process -FilePath (Get-Command ollama).Source -ArgumentList "serve" -WindowStyle Hidden; Start-Sleep -Seconds 5 }
Say "Telechargement du modele visuel local Qwen3-VL 4B (environ 3 a 4 Go)..."
ollama pull qwen3-vl:4b
if ($LASTEXITCODE -ne 0) { Say "Le modele qwen3-vl:4b n'a pas pu etre telecharge. Tu pourras le faire plus tard depuis Freefall." Yellow } else { Say "Modele visuel pret." Green }

Say ""
Say "TERMINE. Journal : $log" Green
Say "Ouvre Freefall depuis le menu Demarrer, choisis le mode local (Ollama) et le modele qwen3-vl:4b."
Say "Freefall v0.3.0 est une preview Windows non signee : garde la main sur les premieres actions et ne lui fais pas faire d'achat ni de suppression."
try { Stop-Transcript | Out-Null } catch {}
Read-Host "Appuie sur Entree pour fermer"
