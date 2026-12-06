# state / care / garden / draw / self-test (extracted from kanban-pet.ps1)
function Get-TodayKey {
  return (Get-Date).ToString("yyyy-MM-dd")
}

function New-Care {
  return [pscustomobject]@{
    water = 0
    fert = 0
    listen = 0
    wDay = ''
    wCount = 0
    fDay = ''
    fCount = 0
    lastWater = ''
    Bloomed = $false
  }
}

function Get-Care($f) {
  if (-not $f.Care) {
    $f | Add-Member -NotePropertyName Care -NotePropertyValue (New-Care) -Force
  }
  $today = Get-TodayKey
  if ([string]$f.Care.wDay -ne $today) {
    $f.Care.wDay = $today
    $f.Care.wCount = 0
  }
  if ([string]$f.Care.fDay -ne $today) {
    $f.Care.fDay = $today
    $f.Care.fCount = 0
  }
  return $f.Care
}

function Apply-WebCare($f, $web) {
  if (-not $web) { return $false }
  $c = Get-Care $f
  $changed = $false
  $wd = ""
  if ($null -ne $web.wDay) { $wd = [string]$web.wDay }
  $fw = [int]$web.water
  $wc = [int]$web.wCount
  if ($wd) {
    if ($wd -gt [string]$c.wDay) {
      $c.wDay = $wd; $c.water = $fw; $c.wCount = $wc; $changed = $true
    } elseif ($wd -eq [string]$c.wDay) {
      if ($fw -gt [int]$c.water) { $c.water = $fw; $changed = $true }
      if ($wc -gt [int]$c.wCount) { $c.wCount = $wc; $changed = $true }
    }
  }
  $fd = ""
  if ($null -ne $web.fDay) { $fd = [string]$web.fDay }
  $ff = [int]$web.fert
  $fc = [int]$web.fCount
  if ($fd) {
    if ($fd -gt [string]$c.fDay) {
      $c.fDay = $fd; $c.fert = $ff; $c.fCount = $fc; $changed = $true
    } elseif ($fd -eq [string]$c.fDay) {
      if ($ff -gt [int]$c.fert) { $c.fert = $ff; $changed = $true }
      if ($fc -gt [int]$c.fCount) { $c.fCount = $fc; $changed = $true }
    }
  }
  $li = [int]$web.listen
  if ($li -gt [int]$c.listen) { $c.listen = $li; $changed = $true }
  $lw = Convert-WebTimeToIso $web.lastWater
  if ($lw) {
    $old = ""
    if ($c.lastWater) { $old = [string]$c.lastWater }
    if ((-not $old) -or ([string]::CompareOrdinal($lw, $old) -gt 0)) { $c.lastWater = $lw }
  }
  return $changed
}

function Get-GrowScore($f) {
  $c = Get-Care $f
  return (([int]$c.fert) * 2) + [int]$c.listen
}

function Get-FullScore($f) {
  return 6
}

function Get-Stage($f) {
  $score = Get-GrowScore $f
  $full = Get-FullScore $f
  if ($score -ge $full) { return "开花" }
  if ($score -ge 3) { return "抽枝" }
  if ($score -ge 1) { return "萌芽" }
  return "种子"
}

function Get-WaterLeft($f) {
  $c = Get-Care $f
  return [Math]::Max(0, 5 - [int]$c.wCount)
}

function Get-FertLeft($f) {
  $c = Get-Care $f
  return [Math]::Max(0, 1 - [int]$c.fCount)
}

function Get-FlowerPetals([string]$stage) {
  switch ($stage) {
    "开花" { return 6 }
    "抽枝" { return 4 }
    "萌芽" { return 3 }
    default { return 2 }
  }
}

function Add-Water($f) {
  if ((Get-WaterLeft $f) -le 0) { return $false }
  $c = Get-Care $f
  $c.water = [int]$c.water + 1
  $c.wCount = [int]$c.wCount + 1
  $c.lastWater = (Get-Date).ToString("o")
  return $true
}

function Add-Fert($f) {
  if ((Get-FertLeft $f) -le 0) { return $false }
  $c = Get-Care $f
  $c.fert = [int]$c.fert + 1
  $c.fCount = [int]$c.fCount + 1
  return $true
}

function Add-Listen($f) {
  $c = Get-Care $f
  $c.listen = [int]$c.listen + 1
  return $true
}

function Convert-LegacyCare($old) {
  $c = New-Care
  $n = [Math]::Max(0, [Math]::Min(99, [int]$old))
  $c.water = $n
  $c.wCount = [Math]::Min(5, $n)
  $c.wDay = Get-TodayKey
  $c.lastWater = (Get-Date).ToString("o")
  return $c
}
function Invoke-CareSelfTest {
  $script:SelfTestFail = $false
  function Assert-Care($cond, $msg) {
    if ($cond) { Write-Host "ok: $msg" }
    else { Write-Host "FAIL: $msg"; $script:SelfTestFail = $true }
  }
  $f = [pscustomobject]@{ Name = "测试"; Poem = ""; Color = "#FFF"; Care = (New-Care) }
  [void](Add-Water $f)
  [void](Add-Water $f)
  [void](Add-Water $f)
  Assert-Care ((Get-Stage $f) -ne "开花") "3 次浇水不开花"
  Assert-Care ([int](Get-Care $f).wCount -eq 3) "3 次计数=3"
  Assert-Care ((Get-FlowerPetals (Get-Stage $f)) -eq 2) "种子 2 瓣"
  [void](Add-Water $f)
  [void](Add-Water $f)
  Assert-Care ((Get-WaterLeft $f) -eq 0) "5 次封顶"
  $before = [int](Get-Care $f).water
  [void](Add-Water $f)
  Assert-Care ([int](Get-Care $f).water -eq $before) "第 6 次不增"
  [void](Add-Fert $f)
  Assert-Care ([int](Get-Care $f).fCount -eq 1) "施肥 1"
  Assert-Care ((Get-FertLeft $f) -eq 0) "施肥封顶"
  $beforeF = [int](Get-Care $f).fert
  [void](Add-Fert $f)
  Assert-Care ([int](Get-Care $f).fert -eq $beforeF) "第 2 次施肥不增"
  Assert-Care ((Get-GrowScore $f) -eq 2) "1 肥=2 分"
  Assert-Care ((Get-Stage $f) -eq "萌芽") "1 肥=萌芽"
  for ($i = 0; $i -lt 4; $i++) { [void](Add-Listen $f) }
  Assert-Care ((Get-GrowScore $f) -eq 6) "1 肥+4 听=6"
  Assert-Care ((Get-Stage $f) -eq "开花") "6 分开花"
  Assert-Care ((Get-FlowerPetals "开花") -eq 6) "开花 6 瓣"
  (Get-Care $f).wDay = (Get-Date).AddDays(-1).ToString("yyyy-MM-dd")
  (Get-Care $f).fDay = (Get-Date).AddDays(-1).ToString("yyyy-MM-dd")
  Assert-Care ((Get-WaterLeft $f) -eq 5) "跨日水重置"
  Assert-Care ((Get-FertLeft $f) -eq 1) "跨日肥重置"
  Assert-Care ([int](Get-Care $f).water -ge 3) "跨日水总量保留"
  $c = Convert-LegacyCare 3
  Assert-Care ($c.water -eq 3 -and $c.wCount -eq 3 -and $c.fert -eq 0 -and -not $c.Bloomed) "v1 迁移"
  return (-not $script:SelfTestFail)
}
function Save-Garden {
  try {
    $rows = @()
    foreach ($f in $script:Flowers) {
      $c = Get-Care $f
      $rows += [pscustomobject]@{
        name = $f.Name
        water = [int]$c.water
        fert = [int]$c.fert
        listen = [int]$c.listen
        wDay = [string]$c.wDay
        wCount = [int]$c.wCount
        fDay = [string]$c.fDay
        fCount = [int]$c.fCount
        lastWater = [string]$c.lastWater
        bloomed = [bool]$c.Bloomed
        webId = [string]$f.webId
        webName = [string]$f.webName
      }
    }
    @{ version = 3; index = [int]$script:FlowerIndex; flowers = $rows } | ConvertTo-Json -Depth 4 -Compress |
      Set-Content -LiteralPath $script:GardenFile -Encoding UTF8
  } catch { }
}

function Load-Garden {
  $migrated = $false
  if (Test-Path -LiteralPath $script:GardenFile) {
    try {
      $d = Get-Content -LiteralPath $script:GardenFile -Raw | ConvertFrom-Json
      if ($null -ne $d.index) {
        $script:FlowerIndex = [Math]::Max(0, [Math]::Min($script:Flowers.Count - 1, [int]$d.index))
      }
      if ($d.version -ge 2 -and $d.flowers) {
        $i = 0
        foreach ($row in @($d.flowers)) {
          if ($i -lt $script:Flowers.Count) {
            $c = New-Care
            $c.water = [Math]::Max(0, [Math]::Min(99, [int]$row.water))
            $c.fert = [Math]::Max(0, [int]$row.fert)
            $c.listen = [Math]::Max(0, [int]$row.listen)
            $c.wDay = [string]$row.wDay
            $c.wCount = [Math]::Max(0, [Math]::Min(5, [int]$row.wCount))
            $c.fDay = [string]$row.fDay
            $c.fCount = [Math]::Max(0, [Math]::Min(1, [int]$row.fCount))
            $c.lastWater = [string]$row.lastWater
            $c.Bloomed = [bool]$row.bloomed
            $script:Flowers[$i] | Add-Member -NotePropertyName Care -NotePropertyValue $c -Force
            if ($row.webId) { $script:Flowers[$i] | Add-Member -NotePropertyName webId -NotePropertyValue ([string]$row.webId) -Force }
          }
          $i++
        }
      } elseif ($d.water) {
        try { Copy-Item -LiteralPath $script:GardenFile -Destination ($script:GardenFile + ".v1.bak") -Force } catch { }
        $i = 0
        foreach ($w in @($d.water)) {
          if ($i -lt $script:Flowers.Count) {
            $script:Flowers[$i] | Add-Member -NotePropertyName Care -NotePropertyValue (Convert-LegacyCare ([int]$w)) -Force
            $migrated = $true
          }
          $i++
        }
      }
    } catch { }
  }
  Show-Flower
  if ($migrated) { Save-Garden }
}

function Draw-Flower-Art {
  $fc = $script:FlowerCanvas
  if (-not $fc) { return }
  $fc.Children.Clear()
  $f = $script:Flowers[$script:FlowerIndex]
  $petals = Get-FlowerPetals (Get-Stage $f)

  # 植株单独放一层，绕根部 (28,90) 缩放——换花时老花要缩回土里、新花要从土里长出来
  $plant = New-Object System.Windows.Controls.Canvas
  $plant.Width = 56; $plant.Height = 92
  $plant.IsHitTestVisible = $false
  $ps = New-Object System.Windows.Media.ScaleTransform(1, 1)
  $ps.CenterX = 28; $ps.CenterY = 90
  $plant.RenderTransform = $ps
  $script:CardPlantScale = $ps
  [void]$fc.Children.Add($plant)

  $stem = New-Object System.Windows.Shapes.Line
  $stem.X1 = 28; $stem.Y1 = 90; $stem.X2 = 28; $stem.Y2 = 52
  $stem.Stroke = New-PetBrush "#6B8E5A"; $stem.StrokeThickness = 2
  [void]$plant.Children.Add($stem)

  $leaf = New-Object System.Windows.Shapes.Ellipse
  $leaf.Width = 16; $leaf.Height = 8; $leaf.Fill = New-PetBrush "#7FA86A"
  [System.Windows.Controls.Canvas]::SetLeft($leaf, 12); [System.Windows.Controls.Canvas]::SetTop($leaf, 66)
  $lr = New-Object System.Windows.Media.RotateTransform(-28); $lr.CenterX = 8; $lr.CenterY = 4
  $leaf.RenderTransform = $lr
  [void]$plant.Children.Add($leaf)

  $leaf2 = New-Object System.Windows.Shapes.Ellipse
  $leaf2.Width = 16; $leaf2.Height = 8; $leaf2.Fill = New-PetBrush "#7FA86A"
  [System.Windows.Controls.Canvas]::SetLeft($leaf2, 28); [System.Windows.Controls.Canvas]::SetTop($leaf2, 73)
  $lr2 = New-Object System.Windows.Media.RotateTransform(24); $lr2.CenterX = 8; $lr2.CenterY = 4
  $leaf2.RenderTransform = $lr2
  [void]$plant.Children.Add($leaf2)

  $cx = 28; $cy = 42
  for ($k = 0; $k -lt $petals; $k++) {
    $ang = 2 * [Math]::PI * $k / $petals
    $px = $cx + [Math]::Cos($ang) * 11 - 4.5
    $py = $cy + [Math]::Sin($ang) * 11 - 7.5
    $p = New-Object System.Windows.Shapes.Ellipse
    $p.Width = 9; $p.Height = 15; $p.Fill = New-PetBrush $f.Color
    [System.Windows.Controls.Canvas]::SetLeft($p, $px)
    [System.Windows.Controls.Canvas]::SetTop($p, $py)
    $pr = New-Object System.Windows.Media.RotateTransform(($ang * 180 / [Math]::PI + 90))
    $pr.CenterX = 4.5; $pr.CenterY = 7.5
    $p.RenderTransform = $pr
    [void]$plant.Children.Add($p)
  }

  $center = New-Object System.Windows.Shapes.Ellipse
  $center.Width = 10; $center.Height = 10; $center.Fill = New-PetBrush "#F2CC32"
  [System.Windows.Controls.Canvas]::SetLeft($center, 23); [System.Windows.Controls.Canvas]::SetTop($center, 37)
  [void]$plant.Children.Add($center)
}

function Draw-GroundPot {
  $pc = $script:PotHost
  if (-not $pc) { return }
  $pc.Children.Clear()
  $f = $script:Flowers[$script:FlowerIndex]
  $petals = Get-FlowerPetals (Get-Stage $f)

  $body = New-Object System.Windows.Shapes.Polygon
  $pts = New-Object System.Windows.Media.PointCollection
  foreach ($xy in @(@(8, 18), @(40, 18), @(34, 42), @(14, 42))) {
    $pts.Add((New-Object System.Windows.Point($xy[0], $xy[1])))
  }
  $body.Points = $pts
  $body.Fill = New-PetBrush "#C98B6B"
  $body.Stroke = New-PetBrush "#A97055"
  $body.StrokeThickness = 1
  [void]$pc.Children.Add($body)

  $rim = New-Object System.Windows.Shapes.Ellipse
  $rim.Width = 36
  $rim.Height = 7
  $rim.Fill = New-PetBrush "#D49A78"
  [System.Windows.Controls.Canvas]::SetLeft($rim, 6)
  [System.Windows.Controls.Canvas]::SetTop($rim, 15)
  [void]$pc.Children.Add($rim)

  $soil = New-Object System.Windows.Shapes.Ellipse
  $soil.Width = 30
  $soil.Height = 5
  $soil.Fill = New-PetBrush "#4A382C"
  [System.Windows.Controls.Canvas]::SetLeft($soil, 9)
  [System.Windows.Controls.Canvas]::SetTop($soil, 19)
  [void]$pc.Children.Add($soil)

  # 植株单独放一层，绕根部（盆土表面 24,20）缩放——换花时老花缩回土里、新花从土里长出来
  $plant = New-Object System.Windows.Controls.Canvas
  $plant.Width = 48; $plant.Height = 44
  $plant.IsHitTestVisible = $false
  $ps = New-Object System.Windows.Media.ScaleTransform(1, 1)
  $ps.CenterX = 24; $ps.CenterY = 20
  $plant.RenderTransform = $ps
  $script:PotPlantScale = $ps
  [void]$pc.Children.Add($plant)

  $stem = New-Object System.Windows.Shapes.Line
  $stem.X1 = 24; $stem.Y1 = 20; $stem.X2 = 24; $stem.Y2 = 10
  $stem.Stroke = New-PetBrush "#6B8E5A"
  $stem.StrokeThickness = 1.5
  [void]$plant.Children.Add($stem)

  $leaf = New-Object System.Windows.Shapes.Ellipse
  $leaf.Width = 8; $leaf.Height = 4; $leaf.Fill = New-PetBrush "#7FA86A"
  [System.Windows.Controls.Canvas]::SetLeft($leaf, 16); [System.Windows.Controls.Canvas]::SetTop($leaf, 15)
  $lr = New-Object System.Windows.Media.RotateTransform(-25); $lr.CenterX = 4; $lr.CenterY = 2
  $leaf.RenderTransform = $lr
  [void]$plant.Children.Add($leaf)

  $leaf2 = New-Object System.Windows.Shapes.Ellipse
  $leaf2.Width = 8; $leaf2.Height = 4; $leaf2.Fill = New-PetBrush "#7FA86A"
  [System.Windows.Controls.Canvas]::SetLeft($leaf2, 24); [System.Windows.Controls.Canvas]::SetTop($leaf2, 17)
  $lr2 = New-Object System.Windows.Media.RotateTransform(22); $lr2.CenterX = 4; $lr2.CenterY = 2
  $leaf2.RenderTransform = $lr2
  [void]$plant.Children.Add($leaf2)

  $cx = 24
  $cy = 10
  for ($k = 0; $k -lt $petals; $k++) {
    $ang = 2 * [Math]::PI * $k / $petals
    $px = $cx + [Math]::Cos($ang) * 5 - 2
    $py = $cy + [Math]::Sin($ang) * 5 - 4
    $p = New-Object System.Windows.Shapes.Ellipse
    $p.Width = 4; $p.Height = 8; $p.Fill = New-PetBrush $f.Color
    [System.Windows.Controls.Canvas]::SetLeft($p, $px)
    [System.Windows.Controls.Canvas]::SetTop($p, $py)
    $pr = New-Object System.Windows.Media.RotateTransform(($ang * 180 / [Math]::PI + 90))
    $pr.CenterX = 2; $pr.CenterY = 4
    $p.RenderTransform = $pr
    [void]$plant.Children.Add($p)
  }

  $center = New-Object System.Windows.Shapes.Ellipse
  $center.Width = 5; $center.Height = 5; $center.Fill = New-PetBrush "#F2CC32"
  [System.Windows.Controls.Canvas]::SetLeft($center, 21.5); [System.Windows.Controls.Canvas]::SetTop($center, 7.5)
  [void]$plant.Children.Add($center)
}
