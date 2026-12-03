# Funciones compartidas por respaldar-db.ps1 y restaurar-db.ps1.
# (Sin acentos a proposito: Windows PowerShell 5.1 lee los .ps1 sin BOM como ANSI.)

$ErrorActionPreference = 'Stop'
$Proyecto = Split-Path -Parent $PSScriptRoot

# Lee el .env de la raiz (el mismo que usa docker-compose) y devuelve un hashtable.
function Read-GoCafeEnv {
  $vars = @{
    POSTGRES_USER = 'gocafe'
    POSTGRES_DB = 'gocafe'
    BACKUP_DIR = (Join-Path $Proyecto 'backups')
    BACKUP_COPIA_DIR = ''
    BACKUP_DIAS = '30'
  }
  $archivo = Join-Path $Proyecto '.env'
  if (Test-Path $archivo) {
    foreach ($linea in Get-Content $archivo) {
      if ($linea -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') {
        $clave = $Matches[1]
        # Quita un comentario al final de la linea ("BACKUP_DIAS=30   # comentario").
        $valor = ($Matches[2] -replace '\s+#.*$', '').Trim().Trim('"').Trim("'")
        if ($valor -ne '') { $vars[$clave] = $valor }
      }
    }
  }
  return $vars
}

function Write-Log([string]$mensaje, [string]$archivoLog) {
  $linea = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $mensaje
  Write-Host "  $mensaje"
  if ($archivoLog) { Add-Content -Path $archivoLog -Value $linea -Encoding UTF8 }
}

# Los comandos nativos (docker) escriben su progreso en stderr; con 'Stop', PowerShell 5.1 lo tomaria
# como error. Por eso las funciones que los llaman usan 'Continue' y revisan $LASTEXITCODE.
function Test-DockerListo {
  $ErrorActionPreference = 'Continue'
  & docker info *> $null
  return ($LASTEXITCODE -eq 0)
}

# Asegura que Docker Desktop y el contenedor de la base de datos esten encendidos.
# Devuelve $true si tuvo que encender la base (para que el llamador sepa que no estaba corriendo).
function Start-GoCafeDb([string]$usuario, [string]$archivoLog) {
  $ErrorActionPreference = 'Continue'
  if (-not (Test-DockerListo)) {
    Write-Log 'Docker no estaba abierto; abriendo Docker Desktop...' $archivoLog
    $rutas = @(
      (Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\Docker Desktop.exe'),
      (Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe')
    )
    $exe = $rutas | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $exe) { throw 'No encontre Docker Desktop instalado.' }
    Start-Process $exe
    $limite = (Get-Date).AddMinutes(4)
    while (-not (Test-DockerListo)) {
      if ((Get-Date) -gt $limite) { throw 'Docker no respondio despues de 4 minutos.' }
      Start-Sleep -Seconds 3
    }
  }

  Push-Location $Proyecto
  try {
    & docker compose up -d db *> $null
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo encender la base de datos (docker compose up).' }
    $limite = (Get-Date).AddSeconds(60)
    do {
      & docker compose exec -T db pg_isready -U $usuario *> $null
      if ($LASTEXITCODE -eq 0) { return }
      Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $limite)
    throw 'La base de datos no respondio a tiempo.'
  } finally {
    Pop-Location
  }
}

# Ejecuta "docker compose <args>" desde la raiz del proyecto y falla si el comando falla.
function Invoke-Compose([string[]]$argumentos, [string]$queHacia) {
  $ErrorActionPreference = 'Continue'
  Push-Location $Proyecto
  try {
    $salida = & docker compose @argumentos 2>&1
    if ($LASTEXITCODE -ne 0) { throw "$queHacia fallo: $($salida | Out-String)" }
    return $salida
  } finally {
    Pop-Location
  }
}
