# Reveil automatique du PC a 06:00 chaque jour
$ErrorActionPreference = "Continue"
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
Write-Host ("Administrateur : " + $pr.IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator))

# 1. Autoriser les minuteurs de reveil (secteur et batterie)
powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1 | Out-Null
powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1 | Out-Null
powercfg /setactive SCHEME_CURRENT | Out-Null
Write-Host "[1/3] Minuteurs de reveil autorises"

# 2. Taches existantes : autoriser le reveil de la machine
foreach ($nom in @("UsineVideoLocale","UsineAgentDistant")) {
  $t = Get-ScheduledTask -TaskName $nom -ErrorAction SilentlyContinue
  if ($t) {
    $t.Settings.WakeToRun = $true
    $t.Settings.AllowStartIfOnBatteries = $true
    $t.Settings.DontStopIfGoingOnBatteries = $true
    Set-ScheduledTask -TaskName $nom -Settings $t.Settings | Out-Null
    Write-Host ("  " + $nom + " : reveil autorise")
  } else { Write-Host ("  " + $nom + " : absente") }
}

# 3. Tache quotidienne de reveil a 06:00
$action = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c exit 0"
$trigger = New-ScheduledTaskTrigger -Daily -At 06:00
$settings = New-ScheduledTaskSettingsSet -WakeToRun -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName "ReveilPC_06h" -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
Write-Host "[2/3] Tache ReveilPC_06h enregistree"

# Verification
Write-Host "[3/3] Verification"
Get-ScheduledTask -TaskName "ReveilPC_06h" | Select-Object TaskName, State
Get-ScheduledTaskInfo -TaskName "ReveilPC_06h" | Select-Object NextRunTime
powercfg /waketimers

# Etat de la veille : la machine doit etre en veille ou hibernation, pas eteinte
powercfg /a | Select-String -Pattern "Veille|Hibernation|S1|S3|S4|S0" | Select-Object -First 12