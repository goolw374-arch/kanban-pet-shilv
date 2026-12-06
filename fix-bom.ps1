$p = Join-Path (Get-Location) 'kanban-pet.ps1'
$text = [IO.File]::ReadAllText($p)
[IO.File]::WriteAllText($p, $text, [Text.UTF8Encoding]::new($true))
"bom fixed"
