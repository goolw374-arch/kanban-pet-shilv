# UI screenshot self-test: render the real WPF window offscreen and save a PNG.
# Usage: powershell -NoProfile -STA -ExecutionPolicy Bypass -File ui-selftest.ps1
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$pet = Get-Process | Where-Object { $_.MainWindowTitle -like '*看山*' } | Select-Object -First 1
if ($pet) {
  try { $pet | Stop-Process -Force -ErrorAction SilentlyContinue } catch { }
  Start-Sleep -Milliseconds 800
}
$png = Join-Path $root 'ui-selftest.png'
$char = Join-Path $root 'char-selftest.png'
if (Test-Path $png) { Remove-Item $png -Force }
if (Test-Path $char) { Remove-Item $char -Force }
& powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root 'kanban-pet.ps1') -UiTest
if ((Test-Path $png) -and (Test-Path $char) -and (Get-Item $png).Length -gt 20000 -and (Get-Item $char).Length -gt 20000) {
  Write-Host "UI TEST OK: $png / $char"
  exit 0
}
Write-Host "UI TEST FAIL: $png or $char missing/too small"
exit 1
