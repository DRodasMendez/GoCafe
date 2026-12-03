@echo off
title GoCafe - Restaurar un respaldo
rem Reemplaza la base de datos por un respaldo de la carpeta "backups" (ver scripts\restaurar-db.ps1).
rem Antes guarda un respaldo del estado actual, por si hay que deshacerlo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\restaurar-db.ps1"
echo.
pause
