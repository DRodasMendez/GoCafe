# Respaldo de la base de datos de GoCafe.
#
# Crea backups\gocafe_AAAA-MM-DD_HHMMSS.dump (formato propio de pg_dump, comprimido), comprueba que
# se pueda leer, borra los respaldos con mas de BACKUP_DIAS dias y, si BACKUP_COPIA_DIR esta definido
# en el .env, deja ahi una segunda copia (por ejemplo una carpeta de OneDrive, para tenerla fuera
# de esta computadora). Todo queda anotado en backups\respaldos.log.
#
# Uso: respaldar-gocafe.bat (doble clic) o la tarea programada "GoCafe - Respaldo diario".
# (Sin acentos a proposito: Windows PowerShell 5.1 lee los .ps1 sin BOM como ANSI.)

param(
  # Etiqueta opcional que se agrega al nombre del archivo (ej. "antes-de-restaurar").
  [string]$Etiqueta = ''
)

. (Join-Path $PSScriptRoot 'db-comun.ps1')

$cfg = Read-GoCafeEnv
$dir = $cfg.BACKUP_DIR
if (-not [System.IO.Path]::IsPathRooted($dir)) { $dir = Join-Path $Proyecto $dir }
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$log = Join-Path $dir 'respaldos.log'

try {
  Start-GoCafeDb $cfg.POSTGRES_USER $log

  $sufijo = if ($Etiqueta) { "_$Etiqueta" } else { '' }
  $nombre = 'gocafe_{0}{1}.dump' -f (Get-Date -Format 'yyyy-MM-dd_HHmmss'), $sufijo
  $destino = Join-Path $dir $nombre
  $enContenedor = "/tmp/$nombre"

  # Se genera dentro del contenedor y luego se copia: pasar datos binarios por la tuberia de
  # PowerShell 5.1 los corrompe.
  Invoke-Compose @('exec', '-T', 'db', 'pg_dump', '-U', $cfg.POSTGRES_USER, '-d', $cfg.POSTGRES_DB, '-Fc', '-f', $enContenedor) 'pg_dump' | Out-Null
  try {
    # Comprueba que el archivo se pueda leer completo antes de darlo por bueno.
    $tablas = Invoke-Compose @('exec', '-T', 'db', 'pg_restore', '--list', $enContenedor) 'Verificar el respaldo'
    $numTablas = @($tablas | Where-Object { "$_" -match ' TABLE DATA ' }).Count
    Invoke-Compose @('cp', "db:$enContenedor", $destino) 'Copiar el respaldo fuera del contenedor' | Out-Null
  } finally {
    Invoke-Compose @('exec', '-T', 'db', 'rm', '-f', $enContenedor) 'Limpiar archivo temporal' | Out-Null
  }

  $tam = (Get-Item $destino).Length
  if ($tam -le 0) { throw "El respaldo quedo vacio: $destino" }
  Write-Log ('OK  {0}  ({1:N0} KB, {2} tablas con datos)' -f $nombre, ($tam / 1KB), $numTablas) $log

  # Segunda copia fuera de la carpeta del proyecto (opcional).
  if ($cfg.BACKUP_COPIA_DIR) {
    try {
      New-Item -ItemType Directory -Force -Path $cfg.BACKUP_COPIA_DIR | Out-Null
      Copy-Item $destino -Destination $cfg.BACKUP_COPIA_DIR -Force
      Write-Log "Copia guardada tambien en $($cfg.BACKUP_COPIA_DIR)" $log
    } catch {
      Write-Log "AVISO: no se pudo copiar a $($cfg.BACKUP_COPIA_DIR): $($_.Exception.Message)" $log
    }
  }

  # Rotacion: solo borra respaldos de este script, y nunca deja la carpeta sin respaldos.
  $dias = [int]$cfg.BACKUP_DIAS
  $carpetas = @($dir)
  if ($cfg.BACKUP_COPIA_DIR -and (Test-Path $cfg.BACKUP_COPIA_DIR)) { $carpetas += $cfg.BACKUP_COPIA_DIR }
  foreach ($c in $carpetas) {
    $viejos = Get-ChildItem -Path $c -Filter 'gocafe_*.dump' |
      Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$dias) -and $_.Name -ne $nombre }
    foreach ($v in $viejos) {
      Remove-Item $v.FullName -Force
      Write-Log "Borrado por antiguedad (>$dias dias): $($v.Name)" $log
    }
  }
  exit 0
} catch {
  Write-Log "ERROR: $($_.Exception.Message)" $log
  exit 1
}
