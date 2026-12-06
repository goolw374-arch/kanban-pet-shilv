$p='C:\普通对话\看山桌宠\kanban-pet.ps1'
$tokens=$null
$errs=$null
[System.Management.Automation.Language.Parser]::ParseFile($p,[ref]$tokens,[ref]$errs) | Out-Null
if ($errs) { $errs | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" } } else { 'PARSE OK' }
