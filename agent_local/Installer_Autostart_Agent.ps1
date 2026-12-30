$ErrorActionPreference = 'Stop'
$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Host 'Erreur: ouvre PowerShell en administrateur.' -ForegroundColor Red; exit 1 }
$base = 'C:\IA_SOCIAL\agent'
$pyw = 'C:\IA_SOCIAL\venv-usine\Scripts\pythonw.exe'
if (-not (Test-Path $pyw)) { $pyw = 'C:\IA_SOCIAL\venv-usine\Scripts\python.exe' }
if (-not (Test-Path $pyw)) { throw 'Python introuvable dans C:\IA_SOCIAL\venv-usine\Scripts' }
New-Item -ItemType Directory -Force -Path $base | Out-Null
$launcher = Join-Path $base 'lancer_agent.py'
@'
import ssl, runpy
ssl._create_default_https_context = ssl._create_unverified_context
runpy.run_path(r"C:/IA_SOCIAL/agent/agent_v7.py", run_name="__main__")
'@ | Set-Content -Path $launcher -Encoding UTF8
$watchdog = Join-Path $base 'watchdog_agent.ps1'
@'
$ErrorActionPreference = "SilentlyContinue"
$log = "C:\IA_SOCIAL\agent\watchdog.log"
$py = "C:\IA_SOCIAL\venv-usine\Scripts\pythonw.exe"
if (-not (Test-Path $py)) { $py = "C:\IA_SOCIAL\venv-usine\Scripts\python.exe" }
$running = Get-CimInstance Win32_Process | Where-Object { $_.Name -match "^pythonw?\.exe$" -and $_.CommandLine -match "agent_v7\.py|lancer_agent\.py" }
if (-not $running) {
  Start-Process -FilePath $py -ArgumentList "C:\IA_SOCIAL\agent\lancer_agent.py" -WorkingDirectory "C:\IA_SOCIAL\agent" -WindowStyle Hidden
  "$(Get-Date -Format s) agent relance" | Add-Content -Path $log
}
'@ | Set-Content -Path $watchdog -Encoding UTF8
$action = New-ScheduledTaskAction -Execute $pyw -Argument ('"' + $launcher + '"') -WorkingDirectory $base
$logon = New-ScheduledTaskTrigger -AtLogOn -User ($env:USERDOMAIN + '\' + $env:USERNAME)
$logon.Delay = 'PT30S'
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
$principal = New-ScheduledTaskPrincipal -UserId ($env:USERDOMAIN + '\' + $env:USERNAME) -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName 'UsineAgentAuto' -Action $action -Trigger $logon -Settings $settings -Principal $principal -Description 'Relance automatique de l agent d ordres au demarrage de session' -Force | Out-Null
$watchAction = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $watchdog + '"')
$watchTrigger1 = New-ScheduledTaskTrigger -AtLogOn -User ($env:USERDOMAIN + '\' + $env:USERNAME)
$watchTrigger2 = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration (New-TimeSpan -Days 3650)
$watchSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
Register-ScheduledTask -TaskName 'UsineAgentWatchdog' -Action $watchAction -Trigger @($watchTrigger1, $watchTrigger2) -Settings $watchSettings -Principal $principal -Description 'Relance l agent si le processus disparait' -Force | Out-Null
$startup = [Environment]::GetFolderPath('Startup')
$ws = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut((Join-Path $startup 'UsineAgentAuto.lnk'))
$lnk.TargetPath = $pyw
$lnk.Arguments = '"' + $launcher + '"'
$lnk.WorkingDirectory = $base
$lnk.WindowStyle = 7
$lnk.Save()
Start-ScheduledTask -TaskName 'UsineAgentAuto'
Start-Sleep -Seconds 3
Write-Host 'OK: agent lance. Autostart installe: ouverture de session + watchdog toutes les 5 min + raccourci Startup.'
Get-ScheduledTask -TaskName 'UsineAgentAuto', 'UsineAgentWatchdog' | Select-Object TaskName, State
