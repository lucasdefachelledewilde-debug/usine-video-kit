# Installation de l agent distant et du gestionnaire de priorite
$ErrorActionPreference = "Stop"
$base = "C:\IA_SOCIAL\agent"
$raw = "https://raw.githubusercontent.com/lucasdefachelledewilde-debug/usine-video-kit/main/agent_local"
New-Item -ItemType Directory -Force -Path $base | Out-Null

Write-Host "[1/5] Verification de Python..."
$py = "C:\IA_SOCIAL\venv-usine\Scripts\python.exe"
if (-not (Test-Path $py)) { throw "Python du kit introuvable : $py" }
& $py -c "import sys;print(sys.version.split()[0])"

Write-Host "[2/5] Telechargement de l agent..."
Invoke-WebRequest -UseBasicParsing -Uri ($raw + "/agent.py") -OutFile (Join-Path $base "agent.py")
Invoke-WebRequest -UseBasicParsing -Uri ($raw + "/priorite.py") -OutFile (Join-Path $base "priorite.py")

Write-Host "[3/5] Configuration du depot prive..."
Write-Host "Cree un jeton sur https://github.com/settings/personal-access-tokens/new"
Write-Host "  Repository access : Only select repositories -> usine-commandes"
Write-Host "  Permissions : Contents = Read and write"
$jeton = Read-Host "Colle le jeton GitHub (il reste sur ce PC, jamais dans le chat)"
$conf = @{ owner = "lucasdefachelledewilde-debug"; repo = "usine-commandes"; token = $jeton; branche = "main" } | ConvertTo-Json
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $base "config.json"), $conf, $utf8)
if (-not (Test-Path (Join-Path $base "mode.json"))) {
  [IO.File]::WriteAllText((Join-Path $base "mode.json"), '{"mode":"auto","raison":"installation"}', $utf8)
}

Write-Host "[4/5] Test de la connexion au depot..."
$env:PYTHONIOENCODING = "utf-8"
Set-Location $base
$test = "import sys; sys.path.insert(0, r'" + $base + "'); import agent; print('ordres :', len(agent.lister('ordres'))); print(agent.executer({'commande':'ping'})[1])"
& $py -c $test

Write-Host "[5/5] Tache planifiee au demarrage de session..."
$action = New-ScheduledTaskAction -Execute $py -Argument ('"' + (Join-Path $base "agent.py") + '"') -WorkingDirectory $base
$trigger = New-ScheduledTaskTrigger -AtLogOn
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName "UsineAgentDistant" -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName "UsineAgentDistant"
Start-Sleep -Seconds 3
Get-ScheduledTask -TaskName "UsineAgentDistant" | Select-Object TaskName, State

Write-Host ""
Write-Host "Termine. L agent interroge le depot toutes les 60 secondes."
Write-Host "Journal : C:\IA_SOCIAL\agent\agent.log"