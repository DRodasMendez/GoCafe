# Registra (o actualiza) la tarea programada de Windows "GoCafe - Respaldo diario", que ejecuta
# respaldar-db.ps1 todos los dias a la hora indicada. Si la PC esta apagada a esa hora, el respaldo
# se hace en cuanto se encienda. Se ejecuta una sola vez por computadora:
#   powershell -ExecutionPolicy Bypass -File scripts\programar-respaldo.ps1 [-Hora 21:00]
# Para quitarla: Unregister-ScheduledTask -TaskName 'GoCafe - Respaldo diario'
# (Sin acentos a proposito: Windows PowerShell 5.1 lee los .ps1 sin BOM como ANSI.)

param([string]$Hora = '21:00')

$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'respaldar-db.ps1'
$accion = New-ScheduledTaskAction -Execute 'powershell.exe' `
  -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$script`""
$disparador = New-ScheduledTaskTrigger -Daily -At $Hora
$ajustes = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
Register-ScheduledTask -TaskName 'GoCafe - Respaldo diario' -Action $accion -Trigger $disparador -Settings $ajustes `
  -Description 'Respaldo diario de la base de datos de GoCafe (ver README).' -Force | Out-Null
Write-Host "  Tarea 'GoCafe - Respaldo diario' programada todos los dias a las $Hora."
