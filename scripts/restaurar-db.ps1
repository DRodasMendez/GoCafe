# Restaura la base de datos de GoCafe desde un respaldo hecho con respaldar-db.ps1.
#
# ATENCION: reemplaza TODO el contenido de la base por el del respaldo. Antes de hacerlo guarda un
# respaldo del estado actual (gocafe_..._antes-de-restaurar.dump), por si hay que deshacerlo.
#
# Uso: restaurar-gocafe.bat (doble clic) y elegir el respaldo de la lista.
# (Sin acentos a proposito: Windows PowerShell 5.1 lee los .ps1 sin BOM como ANSI.)

param(
  # Ruta del .dump a restaurar. Si no se da, se muestra la lista de respaldos para elegir.
  [string]$Archivo = '',
  # Base de destino. Por defecto la del sistema (POSTGRES_DB); otra sirve para probar un respaldo sin tocar la real.
  [string]$Base = '',
  # No pedir confirmacion (solo se permite si la base de destino NO es la del sistema).
  [switch]$Forzar
)

. (Join-Path $PSScriptRoot 'db-comun.ps1')

$cfg = Read-GoCafeEnv
$usuario = $cfg.POSTGRES_USER
if (-not $Base) { $Base = $cfg.POSTGRES_DB }
$esLaReal = ($Base -eq $cfg.POSTGRES_DB)
if ($Base -cnotmatch '^[a-z_][a-z0-9_]*$') { Write-Host "  Nombre de base invalido: $Base"; exit 1 }

$dir = $cfg.BACKUP_DIR
if (-not [System.IO.Path]::IsPathRooted($dir)) { $dir = Join-Path $Proyecto $dir }
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$log = Join-Path $dir 'respaldos.log'

try {
  # ---------- 1. Elegir el respaldo ----------
  if (-not $Archivo) {
    $lista = @(Get-ChildItem -Path $dir -Filter 'gocafe_*.dump' | Sort-Object LastWriteTime -Descending | Select-Object -First 20)
    if ($lista.Count -eq 0) { throw "No hay respaldos en $dir" }
    Write-Host ''
    Write-Host '  Respaldos disponibles (el 1 es el mas reciente):'
    Write-Host ''
    for ($i = 0; $i -lt $lista.Count; $i++) {
      Write-Host ('   {0,2}) {1}   {2:N0} KB' -f ($i + 1), $lista[$i].Name, ($lista[$i].Length / 1KB))
    }
    Write-Host ''
    $eleccion = Read-Host '  Numero del respaldo a restaurar (Enter para cancelar)'
    if (-not $eleccion) { Write-Host '  Cancelado.'; exit 0 }
    $n = 0
    if (-not [int]::TryParse($eleccion, [ref]$n) -or $n -lt 1 -or $n -gt $lista.Count) { throw "Opcion invalida: $eleccion" }
    $Archivo = $lista[$n - 1].FullName
  }
  if (-not (Test-Path $Archivo)) { throw "No existe el archivo $Archivo" }
  $Archivo = (Resolve-Path $Archivo).Path
  $nombre = Split-Path -Leaf $Archivo

  # ---------- 2. Comprobaciones y confirmacion ----------
  if ($esLaReal) {
    $backend = Get-NetTCPConnection -LocalPort 4000 -State Listen -ErrorAction SilentlyContinue
    if ($backend) {
      throw 'El backend esta encendido. Cierra la ventana "GoCafe - Backend" y vuelve a ejecutar la restauracion.'
    }
  }
  if ($esLaReal -or -not $Forzar) {
    Write-Host ''
    Write-Host "  Se va a REEMPLAZAR todo el contenido de la base '$Base' por el respaldo:"
    Write-Host "     $nombre"
    if ($esLaReal) { Write-Host '  (Antes se guardara un respaldo del estado actual, por si hay que deshacerlo.)' }
    Write-Host ''
    $ok = Read-Host '  Escribe SI para continuar'
    if ($ok -cne 'SI') { Write-Host '  Cancelado, no se cambio nada.'; exit 0 }
  }

  Start-GoCafeDb $usuario $log

  # ---------- 3. Respaldo de seguridad del estado actual ----------
  if ($esLaReal) {
    Write-Host '  Guardando respaldo del estado actual...'
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'respaldar-db.ps1') -Etiqueta 'antes-de-restaurar'
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo respaldar el estado actual; no se restauro nada.' }
  }

  # ---------- 4. Restaurar ----------
  $enContenedor = "/tmp/restaurar_$nombre"
  Invoke-Compose @('cp', $Archivo, "db:$enContenedor") 'Copiar el respaldo al contenedor' | Out-Null
  try {
    # Se valida el archivo ANTES de borrar nada.
    Invoke-Compose @('exec', '-T', 'db', 'pg_restore', '--list', $enContenedor) 'El respaldo esta danado o no es valido;' | Out-Null

    # Base limpia: asi no quedan tablas o columnas que no existian en el respaldo. (Sin comillas en los
    # nombres: PowerShell 5.1 las pierde al pasarlas a docker; por eso arriba se exige un nombre simple.)
    Invoke-Compose @('exec', '-T', 'db', 'psql', '-U', $usuario, '-d', 'postgres', '-v', 'ON_ERROR_STOP=1',
      '-c', "DROP DATABASE IF EXISTS $Base WITH (FORCE);",
      '-c', "CREATE DATABASE $Base OWNER $usuario;") 'Recrear la base' | Out-Null
    Invoke-Compose @('exec', '-T', 'db', 'pg_restore', '-U', $usuario, '-d', $Base, '--no-owner', '--exit-on-error', $enContenedor) 'pg_restore' | Out-Null
  } finally {
    Invoke-Compose @('exec', '-T', 'db', 'rm', '-f', $enContenedor) 'Limpiar archivo temporal' | Out-Null
  }

  Write-Log "RESTAURADO  $nombre  ->  base '$Base'" $log
  if ($esLaReal) { Write-Host '  Listo. Ya puedes volver a encender el sistema con iniciar-gocafe.bat.' }
  exit 0
} catch {
  Write-Log "ERROR al restaurar: $($_.Exception.Message)" $log
  exit 1
}
