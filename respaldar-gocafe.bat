@echo off
title GoCafe - Respaldo de la base de datos
rem Guarda un respaldo de la base de datos en la carpeta "backups" (ver scripts\respaldar-db.ps1).
echo.
echo  GoCafe - Respaldando la base de datos...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\respaldar-db.ps1"
if errorlevel 1 (
  echo.
  echo  El respaldo FALLO. Revisa el mensaje de arriba y backups\respaldos.log.
) else (
  echo.
  echo  Respaldo listo, en la carpeta "backups".
)
echo.
pause
