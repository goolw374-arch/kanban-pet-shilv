function Show-Bubble([string]$text, [double]$seconds = 3.8) {
  if ($seconds -gt 60.0) { $seconds = $seconds / 1000.0 }
  if ($seconds -lt 1.0) { $seconds = 3.5 }
  $script:BubbleText.Text = $text
  $script:BubbleHost.Visibility = [System.Windows.Visibility]::Visible
  # 花卡在窗口顶部，会与气泡重叠：气泡优先，卡片暂时收起
  if ($script:ComposeCard) { $script:ComposeCard.Visibility = [System.Windows.Visibility]::Collapsed }
  $script:BubbleTimer.Stop()
  $script:BubbleTimer.Interval = [TimeSpan]::FromSeconds($seconds)
  $script:BubbleTimer.Start()
}
$script:FxTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:FxTimer.Interval = [TimeSpan]::FromSeconds(1.5)
$script:FxTimer.Add_Tick({
  $script:Fx.Children.Clear()
  $script:FxTimer.Stop()
})
# ============================================================
# 动画状态机 + 浇水几何常量 + 调试日志
# ============================================================
$script:AnimState = 'idle'      # idle | watering | hopping
$script:Hopping  = $false
$script:Watering = $false
$script:PendingWater = $false
# --- 坐标换算常量（Root 网格 260x340，窗口 130x170 + Viewbox 0.5）---
# CharacterHost 240x240，水平居中 / 底部对齐 / 下边距 8
#   → 在 Root 中的左上角 (10, 92)；kanban.png(300x300) 等比缩放 0.8
# 身体旋转枢轴 = CharacterHost.RenderTransformOrigin(0.5,1)
#   → 本地 (120,240) → Root (130,332)
# 身体变换组顺序 Scale(Center 120,240) → Rotate → Translate
$script:PetScale  = 0.8
$script:PetPivotX = 130.0
$script:PetPivotY = 332.0
$script:PetOriginX = 10.0   # CharacterHost 在 Root 中的左上角
$script:PetOriginY = 92.0
# kanban.png 中壶嘴出水口中心（300x300 像素坐标）：玫瑰头那片带孔的出水盘的中心
$script:CanSpoutPngX = 57.0
$script:CanSpoutPngY = 229.0
# 壶嘴出水盘的"轴向"参考点：出水盘 → 壶嘴细管的那一头（用来求水该往哪个方向喷）
$script:CanNeckPngX = 85.0
$script:CanNeckPngY = 245.0
# 花盆落点：PotHost 左 76 / 顶 296，盆口中心本地 (24,17)；落在盆土上、避开花茎
$script:PotLandX = 100.0
$script:PotLandY = 316.0
function Play-Phrase {
  if ($script:SfxPlayer -and $script:Wavs.Count -gt 0) {
    try {
      $script:SfxPlayer.Open([Uri]$script:Wavs[(Get-Random -Maximum $script:Wavs.Count)])
      $script:SfxPlayer.Volume = $script:MasterVolume
      $script:SfxPlayer.Play()
      return
    } catch { }
  }
  if (-not $script:Player) { return }
  try {
    $script:Player.Stop()
    $script:Player.SoundLocation = $script:Wavs[(Get-Random -Maximum $script:Wavs.Count)]
    $script:Player.Load()
    $script:Player.Play()
  } catch { }
}
function New-PetBrush([string]$hex) {
  $c = [System.Windows.Media.ColorConverter]::ConvertFromString($hex)
  return New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]$c)
}
function Play-Note([int]$index) {
  if ($script:SfxPlayer -and $script:NoteWavs.Count -gt $index) {
    try {
      $script:SfxPlayer.Open([Uri]$script:NoteWavs[$index])
      $script:SfxPlayer.Volume = $script:MasterVolume
      $script:SfxPlayer.Play()
      return
    } catch { }
  }
  if (-not $script:NotePlayer -or $script:NoteWavs.Count -eq 0) { return }
  try {
    $script:NotePlayer.Stop()
    $script:NotePlayer.SoundLocation = $script:NoteWavs[$index]
    $script:NotePlayer.Load()
    $script:NotePlayer.Play()
  } catch { }
}
function Draw-Staff {
  $sc = $script:StaffCanvas
  if (-not $sc) { return }
  $sc.Children.Clear()
  for ($i = 0; $i -lt 5; $i++) {
    $ln = New-Object System.Windows.Shapes.Line
    $ln.X1 = 26
    $ln.Y1 = 18 + $i * 14
    $ln.X2 = 172
    $ln.Y2 = $ln.Y1
    $ln.Stroke = New-PetBrush "#C9BFAE"
    $ln.StrokeThickness = 0.9
    [void]$sc.Children.Add($ln)
  }
  $clef = New-Object System.Windows.Controls.TextBlock
  $clef.Text = "𝄞"
  $clef.FontSize = 25
  $clef.Foreground = New-PetBrush "#3A362F"
  $clef.FontFamily = New-Object System.Windows.Media.FontFamily("Segoe UI Symbol")
  [System.Windows.Controls.Canvas]::SetLeft($clef, 0)
  [System.Windows.Controls.Canvas]::SetTop($clef, 14)
  [void]$sc.Children.Add($clef)
  for ($i = 0; $i -lt $script:Notes.Count; $i++) {
    $n = $script:Notes[$i]
    $x = 34 + $i * 12
    $y = 78 - $n.Index * 5.2
    $head = New-Object System.Windows.Shapes.Ellipse
    $head.Width = 8
    $head.Height = 6
    $head.Fill = New-PetBrush "#3A362F"
    [System.Windows.Controls.Canvas]::SetLeft($head, $x)
    [System.Windows.Controls.Canvas]::SetTop($head, $y)
    $rot = New-Object System.Windows.Media.RotateTransform(-20)
    $rot.CenterX = 4
    $rot.CenterY = 3
    $head.RenderTransform = $rot
    [void]$sc.Children.Add($head)
    $stem = New-Object System.Windows.Shapes.Line
    $stem.X1 = $x + 7
    $stem.Y1 = $y + 3
    $stem.X2 = $x + 7
    $stem.Y2 = $y - 17
    $stem.Stroke = New-PetBrush "#3A362F"
    $stem.StrokeThickness = 1
    [void]$sc.Children.Add($stem)
    if ($n.Dur -lt 0.22) {
      $flag = New-Object System.Windows.Shapes.Line
      $flag.X1 = $x + 7
      $flag.Y1 = $y - 17
      $flag.X2 = $x + 13
      $flag.Y2 = $y - 12
      $flag.Stroke = New-PetBrush "#3A362F"
      $flag.StrokeThickness = 1
      [void]$sc.Children.Add($flag)
    }
  }
}
function Draw-Flower {
  $fc = $script:FlowerCanvas
  if (-not $fc) { return }
  $fc.Children.Clear()
  $avg = 0
  foreach ($n in $script:Notes) { $avg += $n.Index }
  if ($script:Notes.Count -gt 0) { $avg = $avg / $script:Notes.Count }
  $petals = 5 + [Math]::Min(4, [Math]::Floor($script:Notes.Count / 2))
  $palette = @("#F7A8BC", "#F6B072", "#F2CC32", "#A8DCA8", "#7FD4D4", "#A5C8EE", "#C9B6EC")
  $col = $palette[[int][Math]::Round($avg) % $palette.Count]
  $stem = New-Object System.Windows.Shapes.Line
  $stem.X1 = 28
  $stem.Y1 = 90
  $stem.X2 = 28
  $stem.Y2 = 52
  $stem.Stroke = New-PetBrush "#6B8E5A"
  $stem.StrokeThickness = 2
  [void]$fc.Children.Add($stem)
  $leaf1 = New-Object System.Windows.Shapes.Ellipse
  $leaf1.Width = 16
  $leaf1.Height = 8
  $leaf1.Fill = New-PetBrush "#7FA86A"
  [System.Windows.Controls.Canvas]::SetLeft($leaf1, 12)
  [System.Windows.Controls.Canvas]::SetTop($leaf1, 66)
  $lr1 = New-Object System.Windows.Media.RotateTransform(-28)
  $lr1.CenterX = 8
  $lr1.CenterY = 4
  $leaf1.RenderTransform = $lr1
  [void]$fc.Children.Add($leaf1)
  $leaf2 = New-Object System.Windows.Shapes.Ellipse
  $leaf2.Width = 16
  $leaf2.Height = 8
  $leaf2.Fill = New-PetBrush "#7FA86A"
  [System.Windows.Controls.Canvas]::SetLeft($leaf2, 28)
  [System.Windows.Controls.Canvas]::SetTop($leaf2, 73)
  $lr2 = New-Object System.Windows.Media.RotateTransform(24)
  $lr2.CenterX = 8
  $lr2.CenterY = 4
  $leaf2.RenderTransform = $lr2
  [void]$fc.Children.Add($leaf2)
  $cx = 28
  $cy = 42
  for ($k = 0; $k -lt $petals; $k++) {
    $ang = 2 * [Math]::PI * $k / $petals
    $px = $cx + [Math]::Cos($ang) * 11 - 4.5
    $py = $cy + [Math]::Sin($ang) * 11 - 7.5
    $p = New-Object System.Windows.Shapes.Ellipse
    $p.Width = 9
    $p.Height = 15
    $p.Fill = New-PetBrush $col
    [System.Windows.Controls.Canvas]::SetLeft($p, $px)
    [System.Windows.Controls.Canvas]::SetTop($p, $py)
    $pr = New-Object System.Windows.Media.RotateTransform(($ang * 180 / [Math]::PI + 90))
    $pr.CenterX = 4.5
    $pr.CenterY = 7.5
    $p.RenderTransform = $pr
    [void]$fc.Children.Add($p)
  }
  $center = New-Object System.Windows.Shapes.Ellipse
  $center.Width = 10
  $center.Height = 10
  $center.Fill = New-PetBrush "#F2CC32"
  [System.Windows.Controls.Canvas]::SetLeft($center, 23)
  [System.Windows.Controls.Canvas]::SetTop($center, 37)
  [void]$fc.Children.Add($center)
  $scale = New-Object System.Windows.Media.ScaleTransform(0.25, 0.25)
  $fc.RenderTransform = $scale
  $sx = New-Object System.Windows.Media.Animation.DoubleAnimation(0.25, 1.0, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(450)))
  $sy = New-Object System.Windows.Media.Animation.DoubleAnimation(0.25, 1.0, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(450)))
  $ease = New-Object System.Windows.Media.Animation.BackEase
  $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  $sx.EasingFunction = $ease
  $sy.EasingFunction = $ease
  $scale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx)
  $scale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy)
}
function Play-Composition {
  if ($script:Notes.Count -eq 0) { return }
  $script:MelodyTimer.Stop()
  $script:MelodyIndex = 0
  $script:MelodyTimer.Interval = [TimeSpan]::FromSeconds([double]$script:Notes[0].Dur)
  $script:MelodyTimer.Start()
}
function Complete-Composition {
  if ($script:Notes.Count -lt 2) {
    $script:FinalizeTimer.Stop()
    return
  }
  $script:Completed = $true
  Draw-Flower
  $script:ComposeHint.Text = "点卡片，去院子继续 →"
  Invoke-Hop
  Play-Composition
}
function Reset-Composition {
  $script:FinalizeTimer.Stop()
  $script:MelodyTimer.Stop()
  if ($script:NotePlayer) { try { $script:NotePlayer.Stop() } catch { } }
  $script:Notes = @()
  $script:Completed = $false
  $script:LastClick = $null
  $script:StaffCanvas.Children.Clear()
  $script:FlowerCanvas.Children.Clear()
  $script:ComposeCard.Visibility = [System.Windows.Visibility]::Collapsed
  Set-CardTextMode
  $script:ComposeHint.Text = "点看山加音"
  Show-Bubble "重来一句：连续点我。" 2600
}
function Add-ComposeNote([double]$hold) {
  $now = [DateTime]::Now
  $gap = 300.0
  if ($script:LastClick) { $gap = ($now - $script:LastClick).TotalMilliseconds }
  if ($script:Completed -or ($script:Notes.Count -gt 0 -and $gap -gt 2600)) {
    $script:Notes = @()
    $script:Completed = $false
    $script:StaffCanvas.Children.Clear()
    $script:FlowerCanvas.Children.Clear()
  }
  $script:LastClick = $now
  $hold = [Math]::Min(650, [Math]::Max(35, $hold))
  $gap = [Math]::Min(1500, [Math]::Max(70, $gap))
  $holdScore = [Math]::Floor(($hold - 35) / 38)
  $gapScore = 0
  if ($gap -lt 180) { $gapScore = 2 }
  elseif ($gap -lt 350) { $gapScore = 1 }
  elseif ($gap -lt 700) { $gapScore = 0 }
  else { $gapScore = -1 }
  $idx = [Math]::Min(9, [Math]::Max(0, [int]$holdScore + [int]$gapScore))
  $dur = 0.46
  if ($gap -lt 180) { $dur = 0.18 }
  elseif ($gap -lt 420) { $dur = 0.30 }
  $script:Notes += [pscustomobject]@{ Index = $idx; Dur = $dur }
  $script:ComposeCard.Visibility = [System.Windows.Visibility]::Visible
  if ($script:StaffCanvas) { $script:StaffCanvas.Background = New-PetBrush "#FFFDF7" }
  Set-CardStaffMode
  $script:BubbleHost.Visibility = [System.Windows.Visibility]::Collapsed
  $script:ComposeHint.Text = "点看山加音 · 停一下开花"
  Play-Note $idx
  Draw-Staff
  $script:FinalizeTimer.Stop()
  $script:FinalizeTimer.Start()
  if ($script:Notes.Count -ge 4) { Complete-Composition }
}
$script:FinalizeTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:FinalizeTimer.Interval = [TimeSpan]::FromSeconds(1.0)
$script:FinalizeTimer.Add_Tick({
  Complete-Composition
  $script:FinalizeTimer.Stop()
})
$script:MelodyIndex = 0
$script:MelodyTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:MelodyTimer.Add_Tick({
  if ($script:MelodyIndex -ge $script:Notes.Count) {
    $script:MelodyTimer.Stop()
    return
  }
  $n = $script:Notes[$script:MelodyIndex]
  Play-Note $n.Index
  $script:MelodyIndex++
  if ($script:MelodyIndex -lt $script:Notes.Count) {
    $script:MelodyTimer.Interval = [TimeSpan]::FromSeconds([double]$n.Dur)
  } else {
    $script:MelodyTimer.Stop()
  }
})
function Open-Yard {
  try {
    $candidates = @()
    # Chrome 优先（用户指定：院子/网页用 Chrome 打开）
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe') }
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe') }
    if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe') }
    # 没装 Chrome 才退回 Edge
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe') }
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe') }
    $browser = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    try { Write-BridgeLog ("open-yard browser=" + $browser + " cand=" + ($candidates -join ";")) } catch { }
    $bridgeUrl = Get-BridgeYardUrl
    if ($bridgeUrl) {
      if ($browser) { Start-Process -FilePath $browser -ArgumentList @($bridgeUrl) } else { Start-Process -FilePath $bridgeUrl }
      return
    }
    $uri = ([System.Uri]::new($html)).AbsoluteUri
    if ($browser) {
      Start-Process -FilePath $browser -ArgumentList @($uri)
    } else {
      Start-Process -FilePath $html
    }
  } catch {
    $script:ComposeHint.Text = "院子打不开：把拾律 html 放到同一文件夹"
    Show-Bubble "院子暂时打不开。" 2600
  }
}
function Enter-Bloom {
  $f = $script:Flowers[$script:FlowerIndex]
  $c = Get-Care $f
  if ((Get-Stage $f) -ne "开花" -or $c.Bloomed) { return }
  $c.Bloomed = $true
  Save-Garden
  Show-Flower
  try { Invoke-Bloom } catch { }
  Play-Flower -NoHop
  Invoke-PlantPulse
}
function Fertilize-Flower {
  if ($script:AnimState -ne 'idle' -or $script:Switching) {
    $script:ComposeHint.Text = "等它忙完这一下 · 再施肥"
    return
  }
  $f = $script:Flowers[$script:FlowerIndex]
  if ((Get-FertLeft $f) -le 0) {
    $script:ComposeHint.Text = "今天施过肥了 · 明天再来"
    return
  }
  [void](Add-Fert $f)
  try { Invoke-Fertilize } catch { }
  Show-Flower
  Save-Garden
  try { Push-PetCare $f } catch { }
  if ((Get-Stage $f) -eq "开花") { Enter-Bloom } else { Invoke-PlantPulse }
}
function Listen-Flower {
  if ($script:AnimState -ne 'idle' -or $script:Switching) {
    $script:ComposeHint.Text = "等它忙完这一下 · 再听花"
    return
  }
  $f = $script:Flowers[$script:FlowerIndex]
  [void](Add-Listen $f)
  Save-Garden
  try { Push-PetCare $f } catch { }
  Show-Flower
  if ((Get-Stage $f) -eq "开花") {
    Enter-Bloom
  } else {
    Invoke-PlantPulse
    Play-Flower
  }
  try { Invoke-Notes } catch { }
}
function Save-Pos {
  try {
    "$([int]$script:Window.Left),$([int]$script:Window.Top)" | Set-Content -LiteralPath $posFile -Encoding ASCII
  } catch { }
}
# route2 rig: IK / stream / splash live in lib/rig.ps1.
. "$root\lib\state.ps1"
. "$root\lib\rig.ps1"
function Set-CardTextMode {
  # 花卡默认形态：三行文字 + 右侧花。五线谱只在作曲时出现，平时藏起来。
  if ($script:StaffCanvas) { $script:StaffCanvas.Visibility = [System.Windows.Visibility]::Collapsed }
  foreach ($el in @($script:FlowerName, $script:FlowerPoem, $script:FlowerWater)) {
    if ($el) { $el.Visibility = [System.Windows.Visibility]::Visible }
  }
}
function Set-CardStaffMode {
  # 作曲形态：左侧整块让给五线谱，文字先收起来，避免谱线和字叠在一起
  if ($script:StaffCanvas) { $script:StaffCanvas.Visibility = [System.Windows.Visibility]::Visible }
  foreach ($el in @($script:FlowerName, $script:FlowerPoem, $script:FlowerWater)) {
    if ($el) { $el.Visibility = [System.Windows.Visibility]::Collapsed }
  }
}
function Show-Flower {
  $f = $script:Flowers[$script:FlowerIndex]
  $c = Get-Care $f
  $stage = Get-Stage $f
  $script:FlowerName.Text = "$($f.Name) · $stage"
  $script:FlowerPoem.Text = $f.Poem
  $wtxt = "💧 $([int]$c.wCount)/5 · 🌱 $([int]$c.fCount)/1"
  if ($null -ne $script:WebNotes) { $wtxt = $wtxt + " · 金$($script:WebNotes)" }
  $script:FlowerWater.Text = $wtxt
  $wLeft = Get-WaterLeft $f
  $fLeft = Get-FertLeft $f
  if ($stage -eq "开花") {
    $hint = "🌸 开了 · 点卡片去院子 →"
  } elseif ($wLeft -le 0 -and $fLeft -le 0) {
    $hint = "今天水肥都够了 · 明天继续 →"
  } elseif ($wLeft -le 0) {
    $hint = "今天浇够了 · 点 🌱 施肥或 🎵 听花"
  } elseif ($fLeft -le 0) {
    $hint = "今天施过肥了 · 点 💧 浇水或 🎵 听花"
  } else {
    $hint = "点 💧 浇水 · 🌱 施肥 · 🎵 听花"
  }
  $script:ComposeHint.Text = $hint
  $script:ComposeCard.Visibility = [System.Windows.Visibility]::Visible
  Set-CardTextMode
  Draw-Flower-Art
  Draw-GroundPot
  if ($script:AnimState -eq 'idle') { Start-IdleAnimations }
}
function Water-Flower {
  if ($script:AnimState -ne 'idle' -or $script:Switching) {
    $script:PendingWater = $true
    $script:ComposeHint.Text = "记下了 · 等它忙完就浇"
    return
  }
  $f = $script:Flowers[$script:FlowerIndex]
  $left = Get-WaterLeft $f
  Write-WaterLog "点击浇水：花=$($f.Name) 今日剩余=$left 状态=$($script:AnimState)"
  if ($left -gt 0) {
    [void](Add-Water $f)
    Show-Flower
    Save-Garden
  try { Push-PetCare $f } catch { }
  } else {
    $script:ComposeHint.Text = "今天浇够了 · 明天再来"
    Write-WaterLog "今日 5 次已满，仅播放浇水动画不计数"
  }
  try {
    [void](Start-RigWater)
  } catch {
    Write-WaterLog ("Start-RigWater 异常: " + $_.Exception.ToString())
    try { $_.Exception.ToString() | Set-Content -LiteralPath (Join-Path $env:TEMP "shilv-water-error.txt") -Encoding UTF8 } catch { }
    Set-AnimState 'idle'
    Invoke-PendingWater
  }
}
function Play-Flower([switch]$NoHop) {
  if ($script:SfxPlayer -and $script:FlowerWavs.Count -gt $script:FlowerIndex) {
    try {
      $script:SfxPlayer.Open([Uri]$script:FlowerWavs[$script:FlowerIndex])
      $script:SfxPlayer.Volume = $script:MasterVolume
      $script:SfxPlayer.Play()
    } catch { }
  } elseif ($script:FlowerPlayer -and $script:FlowerWavs.Count -gt $script:FlowerIndex) {
    try {
      $script:FlowerPlayer.Stop()
      $script:FlowerPlayer.SoundLocation = $script:FlowerWavs[$script:FlowerIndex]
      $script:FlowerPlayer.Load()
      $script:FlowerPlayer.Play()
    } catch { }
  }
  if (-not $NoHop) { Invoke-Hop }
}
function Invoke-PlantWilt {
  # 老花缩回土里：绕根部缩放，ScaleY 1 → 0（不是凭空消失）
  foreach ($sc in @($script:PotPlantScale, $script:CardPlantScale)) {
    if (-not $sc) { continue }
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation
    $a.From = 1.0; $a.To = 0.0
    $a.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(380))
    $sc.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $a)
    $b = New-Object System.Windows.Media.Animation.DoubleAnimation
    $b.From = 1.0; $b.To = 0.65
    $b.Duration = $a.Duration
    $sc.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $b)
  }
}
function Invoke-PlantGrow {
  # 新花从土里长出来：先长茎叶（带植物弹性微颤），再舒展花头
  $backOut = New-Object System.Windows.Media.Animation.BackEase
  $backOut.Amplitude = 0.45
  $backOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  $ease2 = New-Object System.Windows.Media.Animation.BackEase
  $ease2.Amplitude = 0.35
  $ease2.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  foreach ($sc in @($script:PotPlantScale, $script:CardPlantScale)) {
    if (-not $sc) { continue }
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation
    $a.From = 0.0; $a.To = 1.0
    $a.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(360))
    $a.EasingFunction = $backOut
    $sc.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $a)
    $b = New-Object System.Windows.Media.Animation.DoubleAnimation
    $b.From = 0.6; $b.To = 1.0
    $b.BeginTime = [TimeSpan]::FromMilliseconds(280)
    $b.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(240))
    $b.EasingFunction = $ease2
    $sc.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $b)
  }
}
function Next-Flower {
  if ($script:Switching -or $script:AnimState -ne 'idle') { return }   # 换花/浇水/跳跃进行中，忽略
  $script:Switching = $true
  Invoke-Lean
  Invoke-PlantWilt
  Invoke-PetalBurst
  $script:SwitchTimer.Stop()
  $script:SwitchTimer.Start()
}
$script:Walk = [pscustomobject]@{
  Enabled = $false
  Mode = 'idle'
  Dir = -1
  Speed = 1.4
  Left = 0.0
  Feet = 0.0
  Vy = 0.0
  FallFrom = 0.0
  ClimbTarget = 0.0
  WalkTicks = 0
  Tick = 0
  IdleTicks = 0
  PausedUntil = [DateTime]::MinValue
}
$script:Surfaces = @()
function Update-Surfaces {
  try {
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($script:Window)).Handle
    $src = [System.Windows.PresentationSource]::FromVisual($script:Window)
    if (-not $src) { return }
    $m = $src.CompositionTarget.TransformFromDevice
    $work = [System.Windows.SystemParameters]::WorkArea
    $list = @()
    foreach ($i in [PetWindows]::Get($hwnd)) {
      $tl = $m.Transform((New-Object System.Windows.Point($i.Left, $i.Top)))
      $br = $m.Transform((New-Object System.Windows.Point($i.Right, $i.Bottom)))
      $top = $tl.Y
      if ($top -lt ($work.Top + 166)) { continue }
      if ($top -gt ($work.Bottom - 20)) { continue }
      if (($br.X - $tl.X) -lt 80) { continue }
      $list += [pscustomobject]@{ Handle = $i.Handle; Left = $tl.X; Right = $br.X; Top = $top; Bottom = $br.Y; Z = $i.Z }
    }
    $list += [pscustomobject]@{ Handle = [IntPtr]::Zero; Left = $work.Left; Right = $work.Right; Top = $work.Bottom; Bottom = $work.Bottom; Z = 999999 }
    $script:Surfaces = $list
  } catch { }
}
function Get-FloorAt([double]$x, [double]$feet) {
  foreach ($s in $script:Surfaces) {
    if ($x -ge $s.Left -and $x -le $s.Right -and [Math]::Abs($s.Top - $feet) -le 8) { return $s }
  }
  return $null
}
function Get-FloorBelow([double]$x, [double]$from) {
  $best = $null
  foreach ($s in $script:Surfaces) {
    if ($x -ge $s.Left -and $x -le $s.Right -and $s.Top -ge ($from + 8)) {
      if (($null -eq $best) -or ($s.Top -lt $best.Top)) { $best = $s }
    }
  }
  return $best
}
function Get-ClimbWall([double]$x, [double]$feet, [int]$dir) {
  foreach ($s in $script:Surfaces) {
    if ($s.Handle -eq [IntPtr]::Zero) { continue }
    $side = if ($dir -gt 0) { $s.Left } else { $s.Right }
    if ([Math]::Abs($x - $side) -le 14 -and $s.Top -lt ($feet - 12)) {
      return [pscustomobject]@{ Surface = $s; Side = $side }
    }
  }
  return $null
}
function Apply-Walk {
  $work = [System.Windows.SystemParameters]::WorkArea
  $h = 170
  if ($script:Walk.Enabled) { $h = 170 }
  if ([int]$script:Window.Height -ne $h) { $script:Window.Height = $h }
  $left = [Math]::Max($work.Left, [Math]::Min($work.Right - 160, $script:Walk.Left))
  $script:Walk.Left = $left
  if ([double]$script:Window.Left -ne $left) { $script:Window.Left = $left }
  $top = [double]$script:Walk.Feet - ($h - 4)
  if ([double]$script:Window.Top -ne $top) { $script:Window.Top = $top }
  $flip = 1.0
  if ($script:Walk.Enabled -and [int]$script:Walk.Dir -lt 0) { $flip = -1.0 }
  if ($script:KanbanFlip.ScaleX -ne $flip) { $script:KanbanFlip.ScaleX = $flip }
}
function Start-Walk {
  $script:Walk.Enabled = $true
  if ($script:EyeLayer) { $script:EyeLayer.Visibility = [System.Windows.Visibility]::Collapsed }
  if ($script:RigHost) { $script:RigHost.Visibility = [System.Windows.Visibility]::Collapsed }
  if ($script:Kanban) { $script:Kanban.Visibility = [System.Windows.Visibility]::Visible }
  if (Get-Command Stop-KanbanBob -ErrorAction SilentlyContinue) { Stop-KanbanBob }
  if (Get-Command Stop-IdleAnimations -ErrorAction SilentlyContinue) { Stop-IdleAnimations }
  if ($miWalk) { $miWalk.IsChecked = $true }
  $work = [System.Windows.SystemParameters]::WorkArea
  $bodyX = $script:Window.Left + 65
  $bodyX = [Math]::Max($work.Left + 20, [Math]::Min($work.Right - 20, $bodyX))
  $script:Walk.Left = $bodyX - 65
  $script:Walk.Feet = $work.Bottom
  $script:Walk.Dir = -1
  $script:Walk.Mode = 'walk'
  $script:Walk.Vy = 0
  $script:Walk.Tick = 0
  $script:Walk.WalkTicks = 0
  $script:Walk.PausedUntil = [DateTime]::MinValue
  $script:ComposeCard.Visibility = [System.Windows.Visibility]::Collapsed
  $script:Tools.Visibility = [System.Windows.Visibility]::Collapsed
  try { $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $null) } catch { }
  $script:HostRotate.Angle = 0
  Update-Surfaces
  Apply-Walk
  $script:WalkFrameIndex = 0
  if ($script:WalkFrames.Count -gt 0) { $script:Kanban.Source = $script:WalkFrames[0] }
  $script:WalkFrameTimer.Start()
  $script:WalkTimer.Start()
}
function Stop-Walk {
  $script:Walk.Enabled = $false
  if ($miWalk) { $miWalk.IsChecked = $false }
  $script:WalkTimer.Stop()
  $script:WalkFrameTimer.Stop()
  $script:Kanban.Source = $script:KanbanIdleBitmap
  $script:KanbanFlip.ScaleX = 1
  $script:Walk.Mode = 'idle'
  try { $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $null) } catch { }
  $script:HostRotate.Angle = 0
  if ($script:HostTranslate) { $script:HostTranslate.Y = 0; $script:HostTranslate.X = 0 }
  if ($script:HostScale) { $script:HostScale.ScaleX = 1.0; $script:HostScale.ScaleY = 1.0 }
  if (Get-Command Start-KanbanBob -ErrorAction SilentlyContinue) { Start-KanbanBob }
  if ($script:AnimState -eq 'idle' -and (Get-Command Start-IdleAnimations -ErrorAction SilentlyContinue)) { Start-IdleAnimations }
  $script:ComposeCard.Visibility = [System.Windows.Visibility]::Visible
  $script:Tools.Visibility = [System.Windows.Visibility]::Visible
  Show-Flower
  Apply-Walk
  Save-Pos
}
function Toggle-Walk {
  if ($script:Walk.Enabled) { Stop-Walk } else { Start-Walk }
  if ($miWalk) { $miWalk.IsChecked = $script:Walk.Enabled }
}
function Start-Fall {
  $script:Walk.Mode = 'fall'
  $script:Walk.Vy = 0.0
  $script:Walk.FallFrom = $script:Walk.Feet
}
function Start-Climb($wall) {
  $script:Walk.Mode = 'climb'
  $script:Walk.ClimbTarget = $wall.Surface.Top
  $script:Walk.Left = $wall.Side - 65
  Apply-Walk
}
function Invoke-FallLand([double]$vy) {
  if (-not $script:HostScale) { return }
  $imp = [Math]::Min(0.18, [Math]::Max(0.04, $vy * 0.011))
  $backOut = New-Object System.Windows.Media.Animation.BackEase
  $backOut.Amplitude = 0.45
  $backOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  $easeOut = New-Object System.Windows.Media.Animation.QuadraticEase
  $easeOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  $sx = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $sx.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(280))
  [void]$sx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(0))))
  [void]$sx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame((1.0 + $imp * 0.85), [TimeSpan]::FromMilliseconds(75), $easeOut)))
  [void]$sx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(280), $backOut)))
  $sx.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx)
  $sy = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $sy.Duration = $sx.Duration
  [void]$sy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(0))))
  [void]$sy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame((1.0 - $imp), [TimeSpan]::FromMilliseconds(75), $easeOut)))
  [void]$sy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(280), $backOut)))
  $sy.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy)
}
function Update-Walk {
  if (-not $script:Walk.Enabled) { return }
  if ([DateTime]::Now -lt $script:Walk.PausedUntil) { return }
  $w = $script:Walk
  $w.Tick = [int]$w.Tick + 1
  if (($w.Tick % 8) -eq 0) { Update-Surfaces }
  if ($w.Mode -eq 'walk') {
    $fc = [Math]::Max(1, $script:WalkFrames.Count)
    $phase = ([double]$script:WalkFrameIndex / $fc) * 2.0 * [Math]::PI
    $dynSpeed = ([double]$w.Speed * 0.42) * (0.68 + 0.54 * [Math]::Abs([Math]::Sin($phase)))
    $work = [System.Windows.SystemParameters]::WorkArea
    $next = [double]$w.Left + ([int]$w.Dir * $dynSpeed)
    if ($next -le $work.Left + 4 -and [int]$w.Dir -lt 0) {
      $w.Dir = 1; Invoke-FallLand 4.0
    } elseif ($next -ge ($work.Right - 164) -and [int]$w.Dir -gt 0) {
      $w.Dir = -1; Invoke-FallLand 4.0
    }
    $bodyX = $next + 65
    $wall = Get-ClimbWall $bodyX $w.Feet $w.Dir
    if ($wall) { Start-Climb $wall; return }
    $floor = Get-FloorAt $bodyX $w.Feet
    if ($floor) {
      $w.Left = $next
      $w.Feet = $floor.Top
      Apply-Walk
      $script:HostRotate.Angle = ([int]$w.Dir * 1.6) + [Math]::Sin($phase) * 2.2
      if ($script:HostTranslate) { $script:HostTranslate.Y = -[Math]::Abs([Math]::Sin($phase)) * 2.4 }
      if ($script:HostScale) {
        $c = [Math]::Cos($phase)
        $sq = 0.026 * $c * $c
        $script:HostScale.ScaleY = 1.0 - $sq
        $script:HostScale.ScaleX = 1.0 + $sq * 0.65
      }
      $w.WalkTicks = [int]$w.WalkTicks + 1
      if ([int]$w.WalkTicks -gt 350) {
        $w.Mode = 'idle'; $w.IdleTicks = 0
        $script:HostRotate.Angle = 0
        if ($script:HostTranslate) { $script:HostTranslate.Y = 0 }
        if ($script:HostScale) { $script:HostScale.ScaleX = 1.0; $script:HostScale.ScaleY = 1.0 }
      }
      return
    }
    if ($script:HostTranslate) { $script:HostTranslate.Y = 0 }
    Start-Fall
    return
  }
  if ($w.Mode -eq 'fall') {
    $w.Vy = [double]$w.Vy + 1.4
    $w.Feet = [double]$w.Feet + [double]$w.Vy
    $floor = Get-FloorBelow ($w.Left + 65) $w.FallFrom
    if ($floor -and $w.Feet -ge $floor.Top) {
      $impVy = [double]$w.Vy
      $w.Feet = $floor.Top
      $w.Mode = 'walk'
      $w.Vy = 0.0
      $w.WalkTicks = 0
      Apply-Walk
      Invoke-FallLand $impVy
      return
    }
    $work = [System.Windows.SystemParameters]::WorkArea
    if ($w.Feet -ge $work.Bottom) {
      $impVy = [double]$w.Vy
      $w.Feet = $work.Bottom
      $w.Mode = 'walk'
      $w.Vy = 0.0
      $w.WalkTicks = 0
      Apply-Walk
      Invoke-FallLand $impVy
      return
    }
    Apply-Walk
    return
  }
  if ($w.Mode -eq 'climb') {
    $w.Feet = [double]$w.Feet - 3.2
    if ($w.Feet -le $w.ClimbTarget) {
      $w.Feet = $w.ClimbTarget
      $w.Mode = 'walk'
      $w.WalkTicks = 0
    }
    Apply-Walk
    return
  }
  if ($w.Mode -eq 'idle') {
    $w.IdleTicks = [int]$w.IdleTicks + 1
    if ([int]$w.IdleTicks -gt 40) {
      $w.Dir = -[int]$w.Dir
      $w.Mode = 'walk'
      $w.WalkTicks = 0
      Invoke-FallLand 4.5
    }
    return
  }
}
$script:WalkTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:WalkTimer.Interval = [TimeSpan]::FromMilliseconds(20)
$script:WalkTimer.Add_Tick({ Update-Walk })
$script:WalkFrameTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:WalkFrameTimer.Interval = [TimeSpan]::FromMilliseconds(60)
$script:WalkFrameTimer.Add_Tick({
  if (-not $script:Walk.Enabled) { return }
  if ($script:WalkFrames.Count -eq 0) { return }
  $script:WalkFrameIndex = ($script:WalkFrameIndex + 1) % $script:WalkFrames.Count
  $script:Kanban.Source = $script:WalkFrames[$script:WalkFrameIndex]
  $half = [int][Math]::Floor($script:WalkFrames.Count / 2)
  if ($script:WalkFrameIndex -eq 0 -or $script:WalkFrameIndex -eq $half) {
    if ($script:StepPlayer -and $script:StepSfxWav) {
      try { $script:StepPlayer.Open([Uri]$script:StepSfxWav); $script:StepPlayer.Volume = $script:MasterVolume; $script:StepPlayer.Play() } catch { }
    }
    if ($script:Fx) {
      try {
        for ($di = 0; $di -lt 3; $di++) {
          $dust = New-Object System.Windows.Shapes.Ellipse
          $sz = 4.0 + $di * 1.5
          $dust.Width = $sz; $dust.Height = $sz
          $dust.Fill = New-PetBrush "#D9C8A9"
          $dust.Opacity = 0.72
          $dust.IsHitTestVisible = $false
          $bx = 128 - ([int]$script:Walk.Dir * (8 + $di * 5))
          [System.Windows.Controls.Canvas]::SetLeft($dust, $bx)
          [System.Windows.Controls.Canvas]::SetTop($dust, 322 + ($di % 2) * 3)
          $dtr = New-Object System.Windows.Media.TranslateTransform
          $dust.RenderTransform = $dtr
          [void]$script:Fx.Children.Add($dust)
          $dx = -([int]$script:Walk.Dir * (10.0 + $di * 6.0))
          $dxa = New-Object System.Windows.Media.Animation.DoubleAnimation(0, $dx, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(360)))
          $dya = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -(5.0 + $di * 2.5), [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(360)))
          $doa = New-Object System.Windows.Media.Animation.DoubleAnimation(0.72, 0.0, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(360)))
          $dtr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $dxa)
          $dtr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $dya)
          $dust.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $doa)
        }
        $script:FxTimer.Stop(); $script:FxTimer.Interval = [TimeSpan]::FromMilliseconds(420); $script:FxTimer.Start()
      } catch { }
    }
  }
})
function Bar([double]$v, [double]$max = 100) {
  $n = [int][Math]::Round([Math]::Min(1, [Math]::Max(0, $v / $max)) * 3)
  return (("■" * $n) -join "") + (("□" * (3 - $n)) -join "")
}
function Save-Pet {
  if (-not $script:Pet) { return }
  try {
    $script:Pet | ConvertTo-Json -Compress | Set-Content -LiteralPath $script:PetFile -Encoding UTF8
  } catch { }
}
function Load-Pet {
  $script:Pet = [pscustomobject]@{
    water = 70.0
    mood = 70.0
    growth = 0.0
    affinity = 0.0
    coins = 0
    lastTick = (Get-Date).ToString("o")
    tasksDate = (Get-Date).ToString("yyyy-MM-dd")
    taskWater = $false
    taskCompose = $false
    taskListen = $false
    taskAll = $false
  }
  if (Test-Path -LiteralPath $script:PetFile) {
    try {
      $d = Get-Content -LiteralPath $script:PetFile -Raw | ConvertFrom-Json
      if ($null -ne $d.water) { $script:Pet.water = [double]$d.water }
      if ($null -ne $d.mood) { $script:Pet.mood = [double]$d.mood }
      if ($null -ne $d.growth) { $script:Pet.growth = [double]$d.growth }
      if ($null -ne $d.affinity) { $script:Pet.affinity = [double]$d.affinity }
      if ($null -ne $d.coins) { $script:Pet.coins = [int]$d.coins }
      if ($d.lastTick) { $script:Pet.lastTick = [string]$d.lastTick }
      if ($d.tasksDate) { $script:Pet.tasksDate = [string]$d.tasksDate }
      $script:Pet.taskWater = [bool]$d.taskWater
      $script:Pet.taskCompose = [bool]$d.taskCompose
      $script:Pet.taskListen = [bool]$d.taskListen
      $script:Pet.taskAll = [bool]$d.taskAll
    } catch { }
  }
  $level = [Math]::Floor([double]$script:Pet.growth / 20) + 1
  $script:Level = $level
  $stages = @("种子", "嫩芽", "抽枝", "结蕊", "开花", "盛开", "成荫", "传香", "结果", "圆满")
  $script:Stage = $stages[[Math]::Min($stages.Count - 1, $level - 1)]
  $script:LevelText.Text = "Lv.$level · $($script:Stage)"
  Update-Stats
}
function Update-Stats {
  if (-not $script:Pet) { return }
  $now = [DateTime]::Now
  try {
    if ($script:Pet.lastTick) {
      $last = [DateTime]::Parse([string]$script:Pet.lastTick)
      $mins = ($now - $last).TotalMinutes
      if ($mins -gt 0) {
        $dw = [Math]::Floor($mins / 9)
        $dm = [Math]::Floor($mins / 14)
        $script:Pet.water = [Math]::Max(0, [Math]::Min(100, [double]$script:Pet.water - $dw))
        $script:Pet.mood = [Math]::Max(0, [Math]::Min(100, [double]$script:Pet.mood - $dm))
      }
    }
  } catch { }
  $script:Pet.lastTick = $now.ToString("o")
  $today = $now.ToString("yyyy-MM-dd")
  if ([string]$script:Pet.tasksDate -ne $today) {
    $script:Pet.tasksDate = $today
    $script:Pet.taskWater = $false
    $script:Pet.taskCompose = $false
    $script:Pet.taskListen = $false
    $script:Pet.taskAll = $false
  }
}
function Update-Level {
  if (-not $script:Pet) { return }
  $old = $script:Level
  $level = [Math]::Floor([double]$script:Pet.growth / 20) + 1
  $stages = @("种子", "嫩芽", "抽枝", "结蕊", "开花", "盛开", "成荫", "传香", "结果", "圆满")
  $stage = $stages[[Math]::Min($stages.Count - 1, $level - 1)]
  $script:Level = $level
  $script:Stage = $stage
  $script:LevelText.Text = "Lv.$level · $stage"
  if ($level -gt $old -and $script:ComposeCard.Visibility -ne [System.Windows.Visibility]::Visible) {
    Show-Bubble "我升到 Lv.$level · $stage 了。" 3400
  }
}
function Show-Status {
  Update-Stats
  $script:BubbleText.FontSize = 14
  $p = $script:Pet
  $tw = "○"; if ($p.taskWater) { $tw = "✓" }
  $tc = "○"; if ($p.taskCompose) { $tc = "✓" }
  $tl = "○"; if ($p.taskListen) { $tl = "✓" }
  $done = 0
  if ($p.taskWater) { $done++ }
  if ($p.taskCompose) { $done++ }
  if ($p.taskListen) { $done++ }
  $status = "看山 Lv.$($script:Level) $($script:Stage)`n" +
    "水 $(Bar $p.water) $([int]$p.water)`n" +
    "心 $(Bar $p.mood) $([int]$p.mood)`n" +
    "长 $(Bar ($p.growth % 20) 20) $([int]($p.growth % 20))/20`n" +
    "亲 $(Bar $p.affinity) $([int]$p.affinity)`n" +
    "今日 $done/3`n" +
    "♪ $($p.coins)"
  Show-Bubble $status 9000
}
function Award-Task([string]$kind) {
  $first = $false
  if ($kind -eq "water" -and -not $script:Pet.taskWater) {
    $script:Pet.taskWater = $true
    $first = $true
  } elseif ($kind -eq "compose" -and -not $script:Pet.taskCompose) {
    $script:Pet.taskCompose = $true
    $first = $true
  } elseif ($kind -eq "listen" -and -not $script:Pet.taskListen) {
    $script:Pet.taskListen = $true
    $first = $true
  }
  if ($first) {
    $script:Pet.coins = [int]$script:Pet.coins + 1
    Save-Pet
  }
  if ($script:Pet.taskWater -and $script:Pet.taskCompose -and $script:Pet.taskListen -and -not $script:Pet.taskAll) {
    $script:Pet.taskAll = $true
    $script:Pet.coins = [int]$script:Pet.coins + 3
    Save-Pet
    if ($script:ComposeCard.Visibility -ne [System.Windows.Visibility]::Visible) {
      Show-Bubble "今日三件事都做了，+3 音符。" 3000
    }
  }
}
function Care-Water {
  Update-Stats
  if ([double]$script:Pet.water -ge 98) {
    Show-Bubble "喝不下啦，等会儿再浇。" 2600
    return
  }
  $script:Pet.water = [Math]::Min(100, [double]$script:Pet.water + 18)
  $script:Pet.affinity = [Math]::Min(100, [double]$script:Pet.affinity + 1)
  $script:Pet.growth = [double]$script:Pet.growth + 1
  Invoke-Water
  Show-Bubble "喝饱了，叶子挺起来了。" 3000
  Award-Task "water"
  Update-Level
  Save-Pet
}
function Care-Music {
  Update-Stats
  if ([double]$script:Pet.mood -lt 98) {
    $script:Pet.mood = [Math]::Min(100, [double]$script:Pet.mood + 12)
  }
  $script:Pet.affinity = [Math]::Min(100, [double]$script:Pet.affinity + 1)
  $script:Pet.growth = [double]$script:Pet.growth + 1
  if ($script:Notes.Count -gt 0) {
    Play-Composition
  } else {
    Play-Phrase
    Invoke-Notes
  }
  Invoke-Hop
  Show-Bubble "好听，再来一句。" 2600
  Award-Task "listen"
  Update-Level
  Save-Pet
}
function On-Compose-Done {
  Update-Stats
  $script:Pet.mood = [Math]::Min(100, [double]$script:Pet.mood + 8)
  $script:Pet.affinity = [Math]::Min(100, [double]$script:Pet.affinity + 2)
  $script:Pet.growth = [double]$script:Pet.growth + 3
  $script:Pet.coins = [int]$script:Pet.coins + 1
  Award-Task "compose"
  Update-Level
  Save-Pet
}
if ($SelfTest) {
  $ok = Invoke-CareSelfTest
  # Environment.Exit：普通 exit 在 dot-source 的脚本里不会结束宿主进程，脚本会继续
  # 把桌宠跑起来，命令行自检看起来像卡住。先刷 stdout，避免管道输出被吞。
  try { [Console]::Out.Flush() } catch { }
  [Environment]::Exit([int](1 - [int]$ok))
}
Load-Garden
$script:SaveTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:SaveTimer.Interval = [TimeSpan]::FromMilliseconds(450)
$script:SaveTimer.Add_Tick({
  Save-Pos
  $script:SaveTimer.Stop()
})
$window.Add_LocationChanged({
  $script:SaveTimer.Stop()
  $script:SaveTimer.Start()
})
$window.Add_MouseEnter({
  $script:Tools.Opacity = 1
  if ($script:HintReady -and -not $script:Hinted) {
    $script:Hinted = $true
    Show-Bubble "拖我的帽子，可以换个位置。" 4200
  }
})
$window.Add_MouseLeave({
  $script:Tools.Opacity = 1
})
$kanban.Add_MouseLeftButtonDown({
  $script:PressStart = [DateTime]::Now
})
$kanban.Add_MouseLeftButtonUp({
  if ($script:AnimState -ne 'idle' -or $script:Walk.Enabled) { return }
  $hold = 90.0
  if ($script:PressStart) { $hold = ([DateTime]::Now - $script:PressStart).TotalMilliseconds }
  Add-ComposeNote $hold
})
$hat.Add_MouseLeftButtonDown({
  if ($script:Walk.Enabled) { Stop-Walk }
  try { $script:Window.DragMove() } catch { }
  Invoke-FallLand 4.8
  Save-Pos
})
$composeCard.Add_MouseLeftButtonDown({ Open-Yard })
$playBtn.Add_Click({ Listen-Flower })
$waterBtn.Add_Click({ Water-Flower })
$fertBtn.Add_Click({ Fertilize-Flower })
$switchBtn.Add_Click({ Next-Flower })
$yardBtn.Add_Click({ Open-Yard })
if ($birdBtn) { $birdBtn.Add_Click({ Toggle-BirdWalk }) }
$quitBtn.Add_Click({ $script:Window.Close() })
function Update-MenuPlacement {
  $w = [System.Windows.SystemParameters]::WorkArea
  if (($script:Window.Left - 180) -ge $w.Left) {
    $menu.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Left
    $menu.HorizontalOffset = -8
  } else {
    $menu.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Right
    $menu.HorizontalOffset = 8
  }
  $menu.VerticalOffset = 0
}
if ($settingsBtn) {
  $settingsBtn.Add_Click({
    param($s,$e)
    $e.Handled = $true
    $menu.PlacementTarget = $script:Window
    Update-MenuPlacement
    $menu.IsOpen = $true
  })
}
[xml]$menuStyleXml = @"
<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
                    xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Style TargetType="ContextMenu">
    <Setter Property="SnapsToDevicePixels" Value="True"/>
    <Setter Property="OverridesDefaultStyle" Value="True"/>
    <Setter Property="Background" Value="#FFFDF7"/>
    <Setter Property="BorderBrush" Value="#E2DDD2"/>
    <Setter Property="BorderThickness" Value="1"/>
    <Setter Property="Template">
      <Setter.Value>
        <ControlTemplate TargetType="ContextMenu">
          <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                  BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="14" Padding="6,6" Margin="6">
            <Border.Effect>
              <DropShadowEffect BlurRadius="14" ShadowDepth="3" Opacity="0.16" Color="#281E14"/>
            </Border.Effect>
            <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Cycle"/>
          </Border>
        </ControlTemplate>
      </Setter.Value>
    </Setter>
  </Style>
  <Style TargetType="MenuItem">
    <Setter Property="Foreground" Value="#26352E"/>
    <Setter Property="FontFamily" Value="Microsoft YaHei UI, Segoe UI"/>
    <Setter Property="FontSize" Value="12"/>
    <Setter Property="Padding" Value="10,5"/>
    <Setter Property="Template">
      <Setter.Value>
        <ControlTemplate TargetType="MenuItem">
          <Border x:Name="Bd" Background="Transparent" CornerRadius="8" Padding="{TemplateBinding Padding}" Margin="0,1">
            <Grid>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
              </Grid.ColumnDefinitions>
              <ContentPresenter ContentSource="Header" VerticalAlignment="Center"/>
              <TextBlock x:Name="Chk" Grid.Column="1" Text="✓" Foreground="#2C6E49" FontWeight="Bold" Margin="12,0,0,0" Visibility="Collapsed" VerticalAlignment="Center"/>
              <TextBlock x:Name="Arr" Grid.Column="1" Text="›" Foreground="#8A8378" FontSize="14" Margin="12,0,0,0" Visibility="Collapsed" VerticalAlignment="Center"/>
              <Popup x:Name="PART_Popup" Placement="Right" IsOpen="{TemplateBinding IsSubmenuOpen}" AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                <Border Background="#FFFDF7" BorderBrush="#E2DDD2" BorderThickness="1" CornerRadius="12" Padding="5" Margin="4">
                  <StackPanel IsItemsHost="True"/>
                </Border>
              </Popup>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsEnabled" Value="False">
              <Setter Property="Foreground" Value="#8A8378"/>
              <Setter Property="FontSize" Value="11"/>
              <Setter Property="Padding" Value="10,4,10,2"/>
            </Trigger>
            <Trigger Property="IsHighlighted" Value="True">
              <Setter TargetName="Bd" Property="Background" Value="#F2EDE2"/>
            </Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="Chk" Property="Visibility" Value="Visible"/>
            </Trigger>
            <Trigger Property="HasItems" Value="True">
              <Setter TargetName="Arr" Property="Visibility" Value="Visible"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value>
    </Setter>
  </Style>
  <Style TargetType="Separator">
    <Setter Property="Template">
      <Setter.Value>
        <ControlTemplate TargetType="Separator">
          <Border Height="1" Background="#ECE6DA" Margin="8,4"/>
        </ControlTemplate>
      </Setter.Value>
    </Setter>
  </Style>
</ResourceDictionary>
"@
$menu = New-Object System.Windows.Controls.ContextMenu
try {
  $menuRes = [System.Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $menuStyleXml))
  $menu.Resources = $menuRes
} catch { }
$menu.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Left
$hdr1 = New-Object System.Windows.Controls.MenuItem
$hdr1.Header = "互动与走动"
$hdr1.IsEnabled = $false
$menu.Items.Add($hdr1) | Out-Null
$mi1 = New-Object System.Windows.Controls.MenuItem
$mi1.Header = "听这朵花"
$mi1.Add_Click({ Listen-Flower })
$menu.Items.Add($mi1) | Out-Null
$miReset = New-Object System.Windows.Controls.MenuItem
$miReset.Header = "换一朵"
$miReset.Add_Click({ Next-Flower })
$menu.Items.Add($miReset) | Out-Null
$mi2 = New-Object System.Windows.Controls.MenuItem
$mi2.Header = "打开院子"
$mi2.Add_Click({ Open-Yard })
$menu.Items.Add($mi2) | Out-Null
$miBind = New-Object System.Windows.Controls.MenuItem
$miBind.Header = "绑定网页里的花"
$miBind.Add_Click({ Bind-WebFlower })
$menu.Items.Add($miBind) | Out-Null
$miBird = New-Object System.Windows.Controls.MenuItem
$miBird.Header = "遛鸟（提笼遛弯）"
$miBird.Add_Click({ Toggle-BirdWalk })
$menu.Items.Add($miBird) | Out-Null
$mi3 = New-Object System.Windows.Controls.MenuItem
$mi3.Header = "回到右下角"
$mi3.Add_Click({
  if ($script:Walk.Enabled) { Stop-Walk }
  $w = [System.Windows.SystemParameters]::WorkArea
  $script:Window.Left = $w.Right - 160 - 22
  $script:Window.Top = $w.Bottom - 170 - 18
  if ($script:HostRotate) { $script:HostRotate.Angle = 0 }
  if ($script:HostTranslate) { $script:HostTranslate.X = 0; $script:HostTranslate.Y = 0 }
  Invoke-FallLand 6.0
  Show-Bubble "回到右下角啦~" 2.2
  Save-Pos
})
$menu.Items.Add($mi3) | Out-Null
$miStretch = New-Object System.Windows.Controls.MenuItem
$miStretch.Header = "伸懒腰"
$miStretch.Add_Click({ Invoke-Stretch })
$menu.Items.Add($miStretch) | Out-Null
$miYawn = New-Object System.Windows.Controls.MenuItem
$miYawn.Header = "打哈欠"
$miYawn.Add_Click({ Invoke-Yawn })
$menu.Items.Add($miYawn) | Out-Null
$miButter = New-Object System.Windows.Controls.MenuItem
$miButter.Header = "追蝴蝶"
$miButter.Add_Click({ Invoke-Butterfly })
$menu.Items.Add($miButter) | Out-Null
$miMorning = New-Object System.Windows.Controls.MenuItem
$miMorning.Header = "早上好"
$miMorning.Add_Click({ Invoke-Morning })
$menu.Items.Add($miMorning) | Out-Null
$miNight = New-Object System.Windows.Controls.MenuItem
$miNight.Header = "晚上好"
$miNight.Add_Click({ Invoke-Night })
$menu.Items.Add($miNight) | Out-Null
$miWalk = New-Object System.Windows.Controls.MenuItem
$miWalk.Header = ([char]0x81EA).ToString() + ([char]0x7531).ToString() + ([char]0x8D70).ToString() + ([char]0x52A8).ToString()
$miWalk.IsCheckable = $true
$miWalk.IsChecked = $false
$miWalk.Add_Click({ Toggle-Walk })
$menu.Items.Add($miWalk) | Out-Null
$menu.Items.Add((New-Object System.Windows.Controls.Separator)) | Out-Null
$hdr2 = New-Object System.Windows.Controls.MenuItem
$hdr2.Header = "声音与环境"
$hdr2.IsEnabled = $false
$menu.Items.Add($hdr2) | Out-Null
$miAmb = New-Object System.Windows.Controls.MenuItem
$miAmb.Header = "环境音"
$ambItems = @()
foreach ($spec in @(@("关闭","none"), @("雨声","rain"), @("风声","wind"), @("院子虫鸣","crickets"))) {
  $sub = New-Object System.Windows.Controls.MenuItem
  $sub.Header = $spec[0]
  $sub.IsCheckable = $true
  $sub.IsChecked = ($spec[1] -eq "none")
  $sub.Tag = $spec[1]
  $sub.Add_Click({
    param($s, $e)
    foreach ($it in $script:AmbMenuItems) { $it.IsChecked = ($it -eq $s) }
    Set-AmbientSound ([string]$s.Tag)
  })
  $miAmb.Items.Add($sub) | Out-Null
  $ambItems += $sub
}
$script:AmbMenuItems = $ambItems
$menu.Items.Add($miAmb) | Out-Null
$miVol = New-Object System.Windows.Controls.MenuItem
$miVol.Header = "音量（共用）"
$volItems = @()
foreach ($vp in @(@("静音 0%", 0.0), @("轻柔 30%", 0.30), @("适中 65%", 0.65), @("清晰 100%", 1.0))) {
  $vsub = New-Object System.Windows.Controls.MenuItem
  $vsub.Header = $vp[0]
  $vsub.IsCheckable = $true
  $vsub.IsChecked = ([Math]::Abs([double]$vp[1] - 0.65) -lt 0.05)
  $vsub.Tag = [double]$vp[1]
  $vsub.Add_Click({
    param($s, $e)
    foreach ($it in $script:VolMenuItems) { $it.IsChecked = ($it -eq $s) }
    Set-MasterVolume ([double]$s.Tag)
  })
  $miVol.Items.Add($vsub) | Out-Null
  $volItems += $vsub
}
$script:VolMenuItems = $volItems
$menu.Items.Add($miVol) | Out-Null
$menu.Items.Add((New-Object System.Windows.Controls.Separator)) | Out-Null
$hdr3 = New-Object System.Windows.Controls.MenuItem
$hdr3.Header = "智能感知"
$hdr3.IsEnabled = $false
$menu.Items.Add($hdr3) | Out-Null
$miLook = New-Object System.Windows.Controls.MenuItem
$miLook.Header = "追随鼠标"
$miLook.IsCheckable = $true
$miLook.IsChecked = $true
$miLook.Add_Click({
  param($s, $e)
  $script:LookAtMouseEnabled = [bool]$s.IsChecked
  if (-not $script:LookAtMouseEnabled -and $script:AnimState -eq 'idle' -and -not $script:Walk.Enabled) {
    $script:HostRotate.Angle = 0; $script:HostTranslate.X = 0; $script:HostTranslate.Y = 0
  }
})
$menu.Items.Add($miLook) | Out-Null
$miWinAware = New-Object System.Windows.Controls.MenuItem
$miWinAware.Header = "感知浏览器/编辑器台词"
$miWinAware.IsCheckable = $true
$miWinAware.IsChecked = $true
$miWinAware.Add_Click({ param($s, $e); $script:WindowAwareEnabled = [bool]$s.IsChecked })
$menu.Items.Add($miWinAware) | Out-Null
$menu.Items.Add((New-Object System.Windows.Controls.Separator)) | Out-Null
$mi4 = New-Object System.Windows.Controls.MenuItem
$mi4.Header = "退出看山"
$mi4.Add_Click({ $script:Window.Close() })
$menu.Items.Add($mi4) | Out-Null
$window.ContextMenu = $menu
$menu.Add_Opened({
  $script:Walk.PausedUntil = [DateTime]::Now.AddSeconds(30)
  if ($menu.PlacementTarget -ne $script:Window) {
    $menu.PlacementTarget = $script:Window
    Update-MenuPlacement
  }
})
$script:HintReady = $false
$script:Hinted = $false
