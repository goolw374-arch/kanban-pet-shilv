@echo off
start "" powershell -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0kanban-pet.ps1"
exit /b
