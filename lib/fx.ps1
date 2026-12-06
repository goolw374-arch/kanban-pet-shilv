function Update-WarpImage([double]$angleDeg) {
  $script:WarpAngle = $angleDeg
  # 第一遍：上半身绕腰轻微弯腰
  [KanbanWarp]::Render($script:WarpSrc, $script:WarpW, $script:WarpH, $script:WarpBodyWeights,
    $script:WarpBodyPivotX, $script:WarpBodyPivotY, $script:WarpBodyAngle,
    $script:WarpTemp, $script:WarpW, $script:WarpH)
  # 第二遍：在已经弯下腰的上半身里，手腕再抬水壶
  [KanbanWarp]::Render($script:WarpTemp, $script:WarpW, $script:WarpH, $script:WarpWeights,
    $script:WarpPivotX, $script:WarpPivotY, $angleDeg,
    $script:WarpDst, $script:WarpW, $script:WarpH)
  $script:WarpBmp.WritePixels((New-Object System.Windows.Int32Rect(0, 0, $script:WarpW, $script:WarpH)),
    $script:WarpDst, ($script:WarpW * 4), 0)
}
Update-WarpImage 0.0
$kanban.Source = $script:WarpBmp
$wa = [System.Windows.SystemParameters]::WorkArea
$w = 160.0
$h = 170.0
$left = $wa.Right - $w - 22
$top = $wa.Bottom - $h - 18
if (Test-Path -LiteralPath $posFile) {
  try {
    $parts = ((Get-Content -LiteralPath $posFile -Raw).Trim() -split ",")
    if ($parts.Count -eq 2) {
      $lx = [double]$parts[0]
      $ly = [double]$parts[1]
      if ($lx -gt ($wa.Left - 30) -and $lx -lt ($wa.Right - 80) -and $ly -gt ($wa.Top - 30) -and $ly -lt ($wa.Bottom - 80)) {
        $left = $lx
        $top = $ly
      }
    }
  } catch { }
}
$window.Left = $left
$window.Top = $top
$script:KanbanIdleBitmap = $kanban.Source
$script:KanbanFlip = New-Object System.Windows.Media.ScaleTransform
$script:KanbanFlip.ScaleX = 1
$kanban.RenderTransform = New-Object System.Windows.Media.TransformGroup
$kanban.RenderTransform.Children.Add($script:KanbanFlip)
$script:KanbanBob = New-Object System.Windows.Media.TranslateTransform
$kanban.RenderTransform.Children.Add($script:KanbanBob)
$kanban.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
function Start-KanbanBob {
  if (-not $script:KanbanBob) { return }
  $bob = New-Object System.Windows.Media.Animation.DoubleAnimation
  $bob.From = 0
  $bob.To = -5
  $bob.Duration = [System.Windows.Duration]::new([TimeSpan]::FromSeconds(2.1))
  $bob.AutoReverse = $true
  $bob.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
  $ease = New-Object System.Windows.Media.Animation.SineEase
  $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  $bob.EasingFunction = $ease
  $script:KanbanBob.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $bob)
}
function Stop-KanbanBob {
  if (-not $script:KanbanBob) { return }
  $script:KanbanBob.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null)
  $script:KanbanBob.Y = 0
}
Start-KanbanBob
$script:WalkFrames = @()
try {
  $walkDir = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\walk-frames'))
  if (-not (Test-Path -LiteralPath $walkDir)) { $walkDir = Join-Path $root 'walk-frames' }
  for ($wi = 0; $wi -lt 12; $wi++) {
    $wp = Join-Path $walkDir "walk_$wi.png"
    if (Test-Path -LiteralPath $wp) {
      $wb = New-Object System.Windows.Media.Imaging.BitmapImage
      $wb.BeginInit()
      $wb.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
      $wb.UriSource = [Uri]$wp
      $wb.EndInit()
      $wb.Freeze()
      $script:WalkFrames += $wb
    }
  }
} catch { }
$script:WalkFrameIndex = 0
$script:FertBitmap = $null
try {
  $fp = Join-Path $PSScriptRoot '..\fertilize.png'
  if (-not (Test-Path -LiteralPath $fp)) { $fp = Join-Path $PSScriptRoot 'fertilize.png' }
  if (Test-Path -LiteralPath $fp) {
    $fb = New-Object System.Windows.Media.Imaging.BitmapImage
    $fb.BeginInit()
    $fb.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
    $fb.UriSource = [Uri]$fp
    $fb.EndInit()
    $fb.Freeze()
    $script:FertBitmap = $fb
  }
} catch { }
$script:HostTranslate = New-Object System.Windows.Media.TranslateTransform
$script:HostRotate = New-Object System.Windows.Media.RotateTransform(0)
$script:HostScale = New-Object System.Windows.Media.ScaleTransform(1, 1)
$script:HostScale.CenterX = 120
$script:HostScale.CenterY = 240
$hostGroup = New-Object System.Windows.Media.TransformGroup
$hostGroup.Children.Add($script:HostScale) | Out-Null
$hostGroup.Children.Add($script:HostRotate) | Out-Null
$hostGroup.Children.Add($script:HostTranslate) | Out-Null
$hostGrid.RenderTransform = $hostGroup
function Invoke-Hop {
  # 物理青蛙跳：蓄力下蹲 -> 蹬地减速上升(g) -> 自由落体加速(g) -> 触地压缩吸收动能 -> 阻尼回正
  if ($script:AnimState -ne 'idle') { return }
  Set-AnimState 'hopping'
  $script:HopTimer.Stop()
  $script:HopTimer.Start()
  $hx = $script:HopLayer
  if ($hx) { $hx.Children.Clear() }
  $easeOut = New-Object System.Windows.Media.Animation.QuadraticEase
  $easeOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  $easeIn = New-Object System.Windows.Media.Animation.QuadraticEase
  $easeIn.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseIn
  $easeInOut = New-Object System.Windows.Media.Animation.CubicEase
  $easeInOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  $backOut = New-Object System.Windows.Media.Animation.BackEase
  $backOut.Amplitude = 0.45
  $backOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  function New-HopTrack($props) {
    $track = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    foreach ($p in $props) {
      $k = New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame
      $k.Value = [double]$p[0]
      $k.KeyTime = [System.Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromMilliseconds([double]$p[1]))
      if ($p.Count -gt 2 -and $p[2]) { $k.EasingFunction = $p[2] }
      [void]$track.KeyFrames.Add($k)
    }
    $track
  }
  # 垂直位移：下蹲(+5) -> 抛物线上升(-34, EaseOut) -> 自由落体加速(0, EaseIn) -> 踩实(0)
  $ty = New-HopTrack @(
    @(0,0), @(5,85,$easeInOut), @(-34,270,$easeOut), @(0,430,$easeIn), @(0,700)
  )
  $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ty)
  $tx = New-HopTrack @(
    @(0,0), @(5,270,$easeOut), @(5,430), @(0,700,$easeInOut)
  )
  $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $tx)
  # 挤压与拉伸（体积近似守恒）：下蹲压扁 -> 腾空拉长 -> 触地压缩 -> 单次弹性回位
  $sx = New-HopTrack @(
    @(1.0,0), @(1.09,85,$easeInOut), @(0.93,170,$easeOut), @(0.96,270,$easeInOut), @(0.95,410), @(1.12,465,$easeOut), @(1.0,680,$backOut)
  )
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx)
  $sy = New-HopTrack @(
    @(1.0,0), @(0.84,85,$easeInOut), @(1.11,170,$easeOut), @(1.04,270,$easeInOut), @(1.07,410), @(0.83,465,$easeOut), @(1.0,680,$backOut)
  )
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy)
  $rot = New-HopTrack @(
    @(0,0), @(-3.5,250,$easeOut), @(0,430,$easeIn), @(1.5,470,$easeOut), @(0,680,$backOut)
  )
  $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $rot)
  function Add-HopDust([double]$delay, [int]$count, [double]$cx, [double]$cy, [string]$color) {
    if (-not $hx) { return }
    for ($i = 0; $i -lt $count; $i++) {
      $e = New-Object System.Windows.Shapes.Ellipse
      $sz = 3.5 + (Get-Random -Minimum 0 -Maximum 4)
      $e.Width = $sz
      $e.Height = $sz
      $e.Fill = New-PetBrush $color
      $e.Opacity = 0.88
      $e.IsHitTestVisible = $false
      [System.Windows.Controls.Canvas]::SetLeft($e, $cx + (Get-Random -Minimum -18 -Maximum 19))
      [System.Windows.Controls.Canvas]::SetTop($e, $cy + (Get-Random -Minimum -3 -Maximum 4))
      $tr = New-Object System.Windows.Media.TranslateTransform
      $e.RenderTransform = $tr
      [void]$hx.Children.Add($e)
      # 真实重力抛物线尘土：斜上方炸开受空气阻力减速，再受重力落回地面
      $dx = Get-Random -Minimum -24 -Maximum 25
      $peakY = Get-Random -Minimum -18 -Maximum -8
      $ax = New-Object System.Windows.Media.Animation.DoubleAnimation
      $ax.From = 0; $ax.To = $dx; $ax.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(460))
      $ax.BeginTime = [TimeSpan]::FromMilliseconds($delay); $ax.EasingFunction = $easeOut
      $ay = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
      $ay.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(460))
      $ay.BeginTime = [TimeSpan]::FromMilliseconds($delay)
      $k0 = New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))
      $k1 = New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($peakY, [TimeSpan]::FromMilliseconds(180), $easeOut)
      $k2 = New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(2, [TimeSpan]::FromMilliseconds(460), $easeIn)
      [void]$ay.KeyFrames.Add($k0); [void]$ay.KeyFrames.Add($k1); [void]$ay.KeyFrames.Add($k2)
      $ao = New-Object System.Windows.Media.Animation.DoubleAnimation
      $ao.From = 0.88; $ao.To = 0.0; $ao.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(470))
      $ao.BeginTime = [TimeSpan]::FromMilliseconds($delay)
      $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $ax)
      $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
      $e.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $ao)
    }
  }
  function Add-HopRing([double]$delay, [string]$color) {
    if (-not $hx) { return }
    $r = New-Object System.Windows.Shapes.Ellipse
    $r.Width = 30; $r.Height = 10
    $r.Stroke = New-PetBrush $color; $r.StrokeThickness = 1.2
    $r.Fill = New-PetBrush "#00000000"
    $r.Opacity = 0.78; $r.IsHitTestVisible = $false
    [System.Windows.Controls.Canvas]::SetLeft($r, 115)
    [System.Windows.Controls.Canvas]::SetTop($r, 327)
    $st = New-Object System.Windows.Media.ScaleTransform(0.5, 0.5)
    $st.CenterX = 15; $st.CenterY = 5
    $r.RenderTransform = $st
    [void]$hx.Children.Add($r)
    $sx2 = New-Object System.Windows.Media.Animation.DoubleAnimation
    $sx2.From = 0.5; $sx2.To = 1.85; $sx2.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(400))
    $sx2.BeginTime = [TimeSpan]::FromMilliseconds($delay); $sx2.EasingFunction = $easeOut
    $sy2 = New-Object System.Windows.Media.Animation.DoubleAnimation
    $sy2.From = 0.5; $sy2.To = 1.85; $sy2.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(400))
    $sy2.BeginTime = [TimeSpan]::FromMilliseconds($delay); $sy2.EasingFunction = $easeOut
    $so = New-Object System.Windows.Media.Animation.DoubleAnimation
    $so.From = 0.78; $so.To = 0.0; $so.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(410))
    $so.BeginTime = [TimeSpan]::FromMilliseconds($delay)
    $st.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx2)
    $st.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy2)
    $r.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $so)
  }
  # 起跳蹬地轻尘(85ms) + 触地冲击波纹与尘土(430ms)
  Add-HopDust 85 5 130 332 "#D9C8A9"
  Add-HopRing 430 "#A9D5E2"
  Add-HopDust 430 11 135 332 "#D9C8A9"
  Add-HopDust 430 4 135 332 "#8DAE6B"
  if ($hx) {
    for ($i = 0; $i -lt 4; $i++) {
      $s = New-Object System.Windows.Controls.TextBlock
      $s.Text = "✦"
      $s.FontSize = 10 + (Get-Random -Minimum 0 -Maximum 5)
      $s.FontFamily = New-Object System.Windows.Media.FontFamily("Segoe UI Symbol")
      $s.Foreground = New-PetBrush "#E8C96A"
      $s.Opacity = 0.95
      $s.IsHitTestVisible = $false
      [System.Windows.Controls.Canvas]::SetLeft($s, 130 + (Get-Random -Minimum -14 -Maximum 15))
      [System.Windows.Controls.Canvas]::SetTop($s, 326 + (Get-Random -Minimum -8 -Maximum 4))
      $tr = New-Object System.Windows.Media.TranslateTransform
      $s.RenderTransform = $tr
      [void]$hx.Children.Add($s)
      $ax = New-Object System.Windows.Media.Animation.DoubleAnimation
      $ax.From = 0; $ax.To = (Get-Random -Minimum -10 -Maximum 11)
      $ax.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(460))
      $ax.BeginTime = [TimeSpan]::FromMilliseconds(435); $ax.EasingFunction = $easeOut
      $ay = New-Object System.Windows.Media.Animation.DoubleAnimation
      $ay.From = 0; $ay.To = (Get-Random -Minimum -24 -Maximum -12)
      $ay.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(460))
      $ay.BeginTime = [TimeSpan]::FromMilliseconds(435); $ay.EasingFunction = $easeOut
      $ao = New-Object System.Windows.Media.Animation.DoubleAnimation
      $ao.From = 0.95; $ao.To = 0.0; $ao.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(470))
      $ao.BeginTime = [TimeSpan]::FromMilliseconds(435)
      $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $ax)
      $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
      $s.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $ao)
    }
  }
}
$script:BubbleTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:BubbleTimer.Interval = [TimeSpan]::FromSeconds(3.8)
$script:BubbleTimer.Add_Tick({
  $script:BubbleHost.Visibility = [System.Windows.Visibility]::Collapsed
  $script:BubbleText.FontSize = 15
  $script:BubbleTimer.Stop()
  # 气泡消失后把花卡还回来（走动中由 Stop-Walk 负责恢复）
  if ($script:ComposeCard -and $script:AnimState -eq 'idle' -and -not $script:Walk.Enabled) {
    $script:ComposeCard.Visibility = [System.Windows.Visibility]::Visible
  }
})
function Write-WaterLog([string]$msg) {
  # 调试日志：设环境变量 SHILV_WATER_DEBUG=1 后写入 %TEMP%\ShilvKanban\water-debug.log
  if ($env:SHILV_WATER_DEBUG -ne '1') { return }
  try {
    $dir = Join-Path $env:TEMP "ShilvKanban"
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    Add-Content -LiteralPath (Join-Path $dir "water-debug.log") -Value ("{0} {1}" -f (Get-Date).ToString("HH:mm:ss.fff"), $msg) -Encoding UTF8
  } catch { }
}
function Set-AnimState([string]$state) {
  $old = $script:AnimState
  if ($old -eq $state) { return }
  $script:AnimState = $state
  $script:Watering = ($state -eq 'watering')
  $script:Hopping  = ($state -eq 'hopping')
  Write-WaterLog "状态切换: $old -> $state"
  if ($state -eq 'idle') { Start-IdleAnimations } else { if ($script:EyeLayer) { $script:EyeLayer.Visibility = [System.Windows.Visibility]::Collapsed }; Stop-IdleAnimations }
}
function Invoke-PendingWater {
  if (-not $script:PendingWater) { return }
  if ($script:AnimState -ne 'idle' -or $script:Switching) { return }
  $script:PendingWater = $false
  Water-Flower
}
$script:BlinkTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:BlinkTimer.Interval = [TimeSpan]::FromSeconds(5)
$script:BlinkTimer2 = New-Object System.Windows.Threading.DispatcherTimer
$script:BlinkTimer2.Interval = [TimeSpan]::FromMilliseconds(50)
$script:BlinkTimer.Add_Tick({
  $script:BlinkTimer.Stop()
  if ($script:AnimState -ne 'idle') { return }
  $script:BlinkStep = 0
  $script:BlinkTimer2.Start()
})
$script:BlinkTimer2.Add_Tick({
  $script:BlinkStep++
  if ($script:BlinkStep -le 2) {
    $script:Blink.Opacity = 1
    if ($script:EyeLayer) { $script:EyeLayer.Visibility = [System.Windows.Visibility]::Collapsed }
  } else {
    $script:Blink.Opacity = 0
    $script:BlinkTimer2.Stop()
    $script:BlinkTimer.Interval = [TimeSpan]::FromMilliseconds((Get-Random -Minimum 4000 -Maximum 7000))
    $script:BlinkTimer.Start()
  }
})
function Start-IdleAnimations {
  if ($script:Breathing) { return }
  $script:Breathing = $true
  $ease = New-Object System.Windows.Media.Animation.SineEase
  $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  # 体积近似守恒的自然呼吸：吸气时纵向微舒展、横向微收，避免整个人像气球等比膨胀
  $animY = New-Object System.Windows.Media.Animation.DoubleAnimation
  $animY.From = 1.0
  $animY.To = 1.016
  $animY.Duration = [System.Windows.Duration]::new([TimeSpan]::FromSeconds(2.1))
  $animY.AutoReverse = $true
  $animY.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
  $animY.EasingFunction = $ease
  $animX = New-Object System.Windows.Media.Animation.DoubleAnimation
  $animX.From = 1.0
  $animX.To = 0.994
  $animX.Duration = [System.Windows.Duration]::new([TimeSpan]::FromSeconds(2.1))
  $animX.AutoReverse = $true
  $animX.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
  $animX.EasingFunction = $ease
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $animX)
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $animY)
  $script:Blink.Opacity = 0
  $script:BlinkTimer.Interval = [TimeSpan]::FromMilliseconds((Get-Random -Minimum 4000 -Maximum 7000))
  $script:BlinkTimer.Start()
}
function Stop-IdleAnimations {
  $script:Breathing = $false
  $script:BlinkTimer.Stop()
  $script:BlinkTimer2.Stop()
  $script:Blink.Opacity = 0
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
  $script:HostScale.ScaleX = 1.0
  $script:HostScale.ScaleY = 1.0
}
function Get-PetPoint([double]$pngX, [double]$pngY, [double]$angleDeg, [double]$scale, [double]$tx, [double]$ty) {
  # 把 kanban.png 上的点，换算成"身体前倾 angleDeg、缩放 scale、整体平移 (tx,ty)"之后在 Root 中的坐标。
  # 用它求壶嘴尖端的位置，保证水流一定从壶嘴出发，而不是写死的坐标。
  #
  # 这里刻意用 WPF 自己的 Matrix 来算，而不是手推公式：
  # CharacterHost 的 RenderTransformOrigin 是 (0.5,1)=本地(120,240)，
  # TransformGroup 是 [Scale(CenterX=120,CenterY=240) → Rotate → Translate]，
  # 合成顺序是「先缩放 → 再旋转 → 最后平移」，手推公式很容易搞反（之前就踩过这个坑）。
  $sc = New-Object System.Windows.Media.ScaleTransform($scale, $scale)
  $sc.CenterX = 120; $sc.CenterY = 240
  $ro = New-Object System.Windows.Media.RotateTransform($angleDeg)
  $tr = New-Object System.Windows.Media.TranslateTransform($tx, $ty)
  $grp = New-Object System.Windows.Media.TransformGroup
  [void]$grp.Children.Add($sc)
  [void]$grp.Children.Add($ro)
  [void]$grp.Children.Add($tr)
  $m1 = New-Object System.Windows.Media.Matrix(1, 0, 0, 1, -120.0, -240.0)
  $m2 = New-Object System.Windows.Media.Matrix(1, 0, 0, 1, 120.0, 240.0)
  $mat = [System.Windows.Media.Matrix]::Multiply([System.Windows.Media.Matrix]::Multiply($m1, $grp.Value), $m2)
  $local = New-Object System.Windows.Point(($pngX * $script:PetScale), ($pngY * $script:PetScale))
  $p = $mat.Transform($local)
  return New-Object System.Windows.Point(($script:PetOriginX + $p.X), ($script:PetOriginY + $p.Y))
}
function Get-BezierPoint($p0, $p1, $p2, [double]$t) {
  # 二次贝塞尔取点：让水滴沿同一条抛物线运动
  $u = 1.0 - $t
  return New-Object System.Windows.Point(
    ($u * $u * $p0.X + 2 * $u * $t * $p1.X + $t * $t * $p2.X),
    ($u * $u * $p0.Y + 2 * $u * $t * $p1.Y + $t * $t * $p2.Y))
}
function Get-CanPoint([double]$pngX, [double]$pngY, [double]$angleDeg) {
  # 壶上的点随水壶绕握把转（角度取自 $script:WarpAngle 的权重 1 区域），
  # 身体不动，所以直接换算到 Root：CharacterHost 左上角 (10,92) + png 坐标 × 0.8
  # 先随上半身绕腰弯，再随手腕绕握把转
  $bodyRad = $script:WarpBodyAngle * [Math]::PI / 180.0
  $bc = [Math]::Cos($bodyRad)
  $bs = [Math]::Sin($bodyRad)
  $bvx = $pngX - $script:BodyPivotPngX
  $bvy = $pngY - $script:BodyPivotPngY
  $rx = $script:BodyPivotPngX + $bvx * $bc - $bvy * $bs
  $ry = $script:BodyPivotPngY + $bvx * $bs + $bvy * $bc
  $rad = $angleDeg * [Math]::PI / 180.0
  $c = [Math]::Cos($rad)
  $s = [Math]::Sin($rad)
  $vx = $rx - $script:CanPivotPngX
  $vy = $ry - $script:CanPivotPngY
  $rx = $script:CanPivotPngX + $vx * $c - $vy * $s
  $ry = $script:CanPivotPngY + $vx * $s + $vy * $c
  return New-Object System.Windows.Point(
    ($script:PetOriginX + $rx * $script:PetScale),
    ($script:PetOriginY + $ry * $script:PetScale))
}
# 水壶局部变形的逐帧驱动：$frames 是 @(角度, 毫秒) 关键帧表，线性插值
$script:WarpTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:WarpTimer.Interval = [TimeSpan]::FromMilliseconds(16)
$script:WarpTimer.Add_Tick({
  $el = ((Get-Date) - $script:WarpStart).TotalMilliseconds
  $frames = $script:WarpFrames
  $total = [double]$frames[$frames.Count - 1][1]
  if ($el -ge $total) {
    $script:WarpTimer.Stop()
    $script:WarpBodyAngle = 0.0
    Update-WarpImage 0.0
    Write-WaterLog "局部变形结束，回到 0°"
    return
  }
  $ang = [double]$frames[0][0]
  for ($i = 1; $i -lt $frames.Count; $i++) {
    if ($el -le [double]$frames[$i][1]) {
      $t0 = [double]$frames[$i - 1][1]
      $t1 = [double]$frames[$i][1]
      $a0 = [double]$frames[$i - 1][0]
      $a1 = [double]$frames[$i][0]
      $k = if ($t1 -gt $t0) { ($el - $t0) / ($t1 - $t0) } else { 1.0 }
      $ang = $a0 + ($a1 - $a0) * $k
      break
    }
    $ang = [double]$frames[$i][0]
  }
  Update-WarpImage $ang
})
function Start-Warp($frames, $spec) {
  $script:WarpFrames = $frames
  $script:WarpWeights = $spec.Weights
  $script:WarpPivotX = $spec.PivotX
  $script:WarpPivotY = $spec.PivotY
  $script:WarpName = $spec.Name
  $script:WarpStart = Get-Date
  $script:WarpTimer.Stop()
  $script:WarpTimer.Start()
}
function Start-CanWarp($frames) { Start-Warp $frames $script:CanSpec }
$script:HopTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:HopTimer.Interval = [TimeSpan]::FromMilliseconds(900)
$script:HopTimer.Add_Tick({
  $script:HopTimer.Stop()
  if ($script:AnimState -eq 'hopping') { Set-AnimState 'idle' }
  Invoke-PendingWater
})
$script:WaterTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:WaterTimer.Interval = [TimeSpan]::FromSeconds(2.05)
$script:WaterTimer.Add_Tick({
  $script:WaterTimer.Stop()
  Stop-WaterFrames
  Stop-RigWater
  # 浇水结束：自动回到待机状态
  Set-AnimState 'idle'
  Invoke-PendingWater
})
# ============================================================
# 浇水帧序列播放（路线一 demo）
#   frames-water\frame_00.png ... frame_29.png（300x300 RGBA，15fps，约 2s）
#   有帧就走帧序列；没有帧就回退到旧的 Invoke-Water 局部变形。
# ============================================================
$script:WaterFrames = @()
$script:WaterFrameIndex = 0
$script:StaticPetSource = $null
$script:FrameTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:FrameTimer.Interval = [TimeSpan]::FromMilliseconds(66)
$script:FrameTimer.Add_Tick({
  $script:WaterFrameIndex++
  if ($script:WaterFrameIndex -ge $script:WaterFrames.Count) {
    Stop-WaterFrames
    return
  }
  $script:Kanban.Source = $script:WaterFrames[$script:WaterFrameIndex]
})
function Start-WaterFrames {
  if (-not $script:WaterFrames -or $script:WaterFrames.Count -eq 0) { return $false }
  Set-AnimState 'watering'
  if ($script:PotHost) { $script:PotHost.Visibility = [System.Windows.Visibility]::Hidden }
  $script:WaterFrameIndex = 0
  $script:Kanban.Source = $script:WaterFrames[0]
  $script:FrameTimer.Start()
  $script:WaterTimer.Stop()
  $script:WaterTimer.Interval = [TimeSpan]::FromMilliseconds(2050)
  $script:WaterTimer.Start()
  return $true
}
function Stop-WaterFrames {
  if ($script:FrameTimer) { $script:FrameTimer.Stop() }
  if ($script:Kanban -and $script:StaticPetSource) {
    $script:Kanban.Source = $script:StaticPetSource
  }
  if ($script:PotHost) { $script:PotHost.Visibility = [System.Windows.Visibility]::Visible }
  $script:WaterFrameIndex = 0
}
$script:StaticPetSource = $script:Kanban.Source
$script:WaterFramesDir = Join-Path $PSScriptRoot "..\frames-water"
if (Test-Path -LiteralPath $script:WaterFramesDir) {
  Get-ChildItem -LiteralPath $script:WaterFramesDir -Filter "frame_*.png" |
    Sort-Object Name |
    ForEach-Object {
      $bi = New-Object System.Windows.Media.Imaging.BitmapImage
      $bi.BeginInit()
      $bi.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
      $bi.UriSource = New-Object System.Uri($_.FullName)
      $bi.EndInit()
      $bi.Freeze()
      $script:WaterFrames += $bi
    }
  Write-WaterLog ("帧序列加载: " + $script:WaterFrames.Count + " 帧, 目录=" + $script:WaterFramesDir)
}
$script:FertilizeTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:FertilizeTimer.Interval = [TimeSpan]::FromMilliseconds(1450)
$script:FertilizeTimer.Add_Tick({
  $script:FertilizeTimer.Stop()
  if ($script:Kanban -and $script:KanbanIdleBitmap) { $script:Kanban.Source = $script:KanbanIdleBitmap }
  if ($script:AnimState -eq 'fertilizing') { Set-AnimState 'idle' }
  Invoke-PendingWater
})
function Invoke-Notes {
  if ($script:AnimState -eq 'watering') {
    Write-WaterLog "Invoke-Notes 跳过：正在浇水，避免清空水流特效层"
    return
  }
  $script:Fx.Children.Clear()
  $glyphs = @("♪", "♫", "♬", "♪", "♫", "♬")
  $colors = @("#8B6FBF", "#3F8F63", "#D9822B", "#4B7BB5", "#B05A95", "#6E8F3E")
  $rnd = New-Object System.Random
  $sine = New-Object System.Windows.Media.Animation.SineEase
  $sine.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  $easeOut = New-Object System.Windows.Media.Animation.CubicEase
  $easeOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  for ($i = 0; $i -lt $glyphs.Count; $i++) {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $glyphs[$i]
    $t.FontFamily = New-Object System.Windows.Media.FontFamily("Segoe UI Symbol")
    $t.FontSize = 18 + $rnd.Next(0, 10)
    $t.FontWeight = [System.Windows.FontWeights]::ExtraBold
    $brush = New-Object System.Windows.Media.SolidColorBrush
    $brush.Color = [System.Windows.Media.ColorConverter]::ConvertFromString($colors[$i])
    $t.Foreground = $brush
    $glow = New-Object System.Windows.Media.Effects.DropShadowEffect
    $glow.Color = [System.Windows.Media.ColorConverter]::ConvertFromString("#FFFFFF")
    $glow.BlurRadius = 9
    $glow.ShadowDepth = 0
    $glow.Opacity = 0.9
    $t.Effect = $glow
    $t.IsHitTestVisible = $false
    $x = 175 + $rnd.Next(0, 38)
    $y = 136 + $rnd.Next(0, 24)
    [System.Windows.Controls.Canvas]::SetLeft($t, $x)
    [System.Windows.Controls.Canvas]::SetTop($t, $y)
    $script:Fx.Children.Add($t) | Out-Null
    $tg = New-Object System.Windows.Media.TransformGroup
    $st = New-Object System.Windows.Media.ScaleTransform
    $st.ScaleX = 0.85; $st.ScaleY = 0.85
    $rt = New-Object System.Windows.Media.RotateTransform(0)
    $tt = New-Object System.Windows.Media.TranslateTransform
    $tg.Children.Add($st) | Out-Null
    $tg.Children.Add($rt) | Out-Null
    $tg.Children.Add($tt) | Out-Null
    $t.RenderTransform = $tg
    $t.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
    $delay = [TimeSpan]::FromMilliseconds($i * 75)
    $sway = 9 + $rnd.Next(0, 10)
    if (($i % 2) -eq 0) { $sway = -$sway }
    # 多周期空气浮力正弦飘摇
    $xa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $xa.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1750))
    $xa.BeginTime = $delay
    foreach ($pair in @(@(0.0, 0), @($sway, 420), @((-$sway * 0.85), 920), @(($sway * 0.55), 1400), @(0.0, 1750))) {
      $kf = New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$pair[0], [TimeSpan]::FromMilliseconds([double]$pair[1]), $sine)
      [void]$xa.KeyFrames.Add($kf)
    }
    $tt.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $xa)
    # 气动摆角随水平摇摆方向轻晃
    $ra = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $ra.Duration = $xa.Duration
    $ra.BeginTime = $delay
    $tilt = if ($sway -gt 0) { 12.0 } else { -12.0 }
    foreach ($pair in @(@(0.0, 0), @($tilt, 380), @((-$tilt * 0.9), 880), @(($tilt * 0.6), 1360), @(0.0, 1750))) {
      $kf = New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$pair[0], [TimeSpan]::FromMilliseconds([double]$pair[1]), $sine)
      [void]$ra.KeyFrames.Add($kf)
    }
    $rt.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $ra)
    # 初速度轻弹上升后受空气阻力趋于柔和匀速
    $ya = New-Object System.Windows.Media.Animation.DoubleAnimation
    $ya.From = 0
    $ya.To = -64 - $rnd.Next(0, 14)
    $ya.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1750))
    $ya.BeginTime = $delay
    $ya.EasingFunction = $easeOut
    $tt.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ya)
    $sa = New-Object System.Windows.Media.Animation.DoubleAnimation
    $sa.From = 0.75; $sa.To = 1.08
    $sa.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(480))
    $sa.BeginTime = $delay; $sa.AutoReverse = $true; $sa.EasingFunction = $sine
    $st.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sa)
    $st.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sa)
    $oa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $oa.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1750))
    $oa.BeginTime = $delay
    foreach ($pair in @(@(0.0, 0), @(0.95, 220), @(0.88, 1200), @(0.0, 1750))) {
      $kf = New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame($pair[0], [TimeSpan]::FromMilliseconds($pair[1]))
      [void]$oa.KeyFrames.Add($kf)
    }
    $t.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $oa)
  }
  $script:FxTimer.Stop()
  $script:FxTimer.Interval = [TimeSpan]::FromMilliseconds(2250)
  $script:FxTimer.Start()
}
function Invoke-Water {
  # 浇水全流程：进入 watering 状态 → 身体前倾（壶向前下方倾斜）→ 壶嘴出水 → 落点水花/波纹 → 复位
  if ($script:AnimState -eq 'watering') {
    Write-WaterLog "Invoke-Water 被跳过：已在 watering 状态"
    return
  }
  $fx = $script:Fx
  if (-not $fx) {
    Write-WaterLog "Invoke-Water 中止：找不到 FxLayer"
    return
  }
  # ---------- 1. 状态联动：明确进入 watering，结束后由 WaterTimer 自动回 idle ----------
  Set-AnimState 'watering'
  $script:WaterTimer.Stop()
  $script:WaterTimer.Interval = [TimeSpan]::FromMilliseconds(2050)
  $script:WaterTimer.Start()
  $fx.Children.Clear()
  # ---------- 2. 姿态参数 ----------
  # 上半身绕腰转 $leanDeg，脚不动：这是“弯腰浇水”的体态。
  # 头和帽子、手臂、左右手里的水壶/花盆都一起绕腰转；腿在 294 以下保持站立。
  $leanDeg  = -8.0    # 上半身只轻微弯腰（真实弯腰幅度）
  $liftX    = 0.0
  $liftY    = 0.0
  $petScale = 1.0
  $canDeg   = -30.0   # 手腕抬起水壶，壶嘴压低转向花盆
  $script:WarpBodyAngle = $leanDeg
  # 壶嘴尖端（随水壶转角实时换算）与花盆落点
  $spout = Get-CanPoint $script:CanSpoutPngX $script:CanSpoutPngY $canDeg
  $neck  = Get-CanPoint $script:CanNeckPngX  $script:CanNeckPngY  $canDeg
  $land  = New-Object System.Windows.Point($script:PotLandX, $script:PotLandY)
  # 抛物线控制点：沿壶嘴出水盘的轴向（$neck → $spout）喷出去，再受重力落进花盆。
  # 这样水是"喷出来再落下"，而不是一开始就往下淌。
  $ax = $spout.X - $neck.X
  $ay = $spout.Y - $neck.Y
  $al = [Math]::Sqrt($ax * $ax + $ay * $ay)
  if ($al -lt 0.001) { $ax = -1.0; $ay = 0.0; $al = 1.0 }
  $spray = 13.0
  $ctrl  = New-Object System.Windows.Point(($spout.X + $ax / $al * $spray), ($spout.Y + $ay / $al * $spray))
  Write-WaterLog ("壶嘴尖端=({0:N1},{1:N1}) 喷出方向=({2:N2},{3:N2}) 落点=({4:N1},{5:N1}) 壶转角={6}° 身体倾角={7}° 水流长度={8:N1}px" -f `
    $spout.X, $spout.Y, ($ax / $al), ($ay / $al), $land.X, $land.Y, $canDeg, $leanDeg,
    ([Math]::Sqrt([Math]::Pow($land.X - $spout.X, 2) + [Math]::Pow($land.Y - $spout.Y, 2))))
  $deep  = New-PetBrush "#6FB9DA"
  $water = New-PetBrush "#8FD0EA"
  $light = New-PetBrush "#C8ECF8"
  $white = New-PetBrush "#F2FCFF"
  function New-WaterTrack($frames, [double]$totalMs) {
    $t = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $t.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($totalMs))
    foreach ($f in $frames) {
      [void]$t.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame([double]$f[0], [TimeSpan]::FromMilliseconds([double]$f[1]))))
    }
    return $t
  }
  # ---------- 3. 水壶局部变形：绕握把转 $canDeg，手臂跟着带一点 ----------
  Start-CanWarp @(
    @(0, 0), @(($canDeg * 0.5), 110), @($canDeg, 230), @(($canDeg - 2.0), 360), @(($canDeg - 1.0), 460),
    @($canDeg, 660), @(($canDeg + 1.5), 930), @(($canDeg - 1.0), 1220), @($canDeg, 1500),
    @(($canDeg * 0.4), 1650), @(2, 1760), @(0, 1900)
  )
  # ---------- 3b. 身体：完全站直，只留一点呼吸式挤压 ----------
  $angle = New-WaterTrack @( @(0, 0), @(0, 1900) ) 1900
  $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $angle)
  # 面部 overlay 要跟“上半身弯腰”同一角度、同一枢轴，否则闭眼/腮红会浮在头上
  $bodyAngle = New-WaterTrack @( @(0, 0), @($leanDeg, 260), @($leanDeg, 1450), @(0, 1650), @(0, 1900) ) 1900
  $ty = New-WaterTrack @( @(0, 0), @(0, 1900) ) 1900
  $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ty)
  $tx = New-WaterTrack @( @(0, 0), @(0, 1900) ) 1900
  $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $tx)
  # 呼吸式挤压（基准 = $petScale，必须和 Get-PetPoint 用的缩放一致）
  # 注意：PowerShell 的逗号运算符优先级高于 *，所以每个值都要加括号，否则
  # @($petScale * 1.05, 112) 会被解析成 $petScale * @(1.05,112) 而报错。
  $sx = New-WaterTrack @(
    @($petScale, 0), @(($petScale * 1.03), 112), @(($petScale * 0.985), 224), @($petScale, 350),
    @(($petScale * 1.012), 630), @(($petScale * 0.995), 910), @(($petScale * 1.010), 1225),
    @($petScale, 1505), @(($petScale * 0.98), 1645), @(($petScale * 1.01), 1750), @($petScale, 1900)
  ) 1900
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx)
  $sy = New-WaterTrack @(
    @($petScale, 0), @(($petScale * 0.97), 112), @(($petScale * 1.015), 224), @($petScale, 350),
    @(($petScale * 0.992), 630), @(($petScale * 1.006), 910), @(($petScale * 0.994), 1225),
    @($petScale, 1505), @(($petScale * 1.02), 1645), @(($petScale * 0.99), 1750), @($petScale, 1900)
  ) 1900
  $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy)
  # ---------- 4. 表情：闭眼 + 腮红（跟随身体一起转、一起平移） ----------
  $faceFade = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $faceFade.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1750))
  [void]$faceFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
  [void]$faceFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(1, [TimeSpan]::FromMilliseconds(252))))
  [void]$faceFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(1, [TimeSpan]::FromMilliseconds(1526))))
  [void]$faceFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(1652))))
  # 表情层与 CharacterHost 完全同构：240x240 @ Root(10,92)、RenderTransformOrigin(0.5,1)、
  # TransformGroup = [Scale(Center 120,240) → Rotate → Translate]。
  # 这样闭眼 / 腮红 / 星光会和身体做同一套变换，不会因为变换顺序不一致而错位。
  # 注意：子元素坐标要写成"身体本地坐标"（= Root 坐标 - (10,92)）。
  $face = New-Object System.Windows.Controls.Canvas
  $face.Width = 240
  $face.Height = 240
  $face.IsHitTestVisible = $false
  $face.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 1)
  [System.Windows.Controls.Canvas]::SetLeft($face, $script:PetOriginX)
  [System.Windows.Controls.Canvas]::SetTop($face, $script:PetOriginY)
  $faceScale = New-Object System.Windows.Media.ScaleTransform(1, 1)
  $faceScale.CenterX = 120
  $faceScale.CenterY = 240
  $faceRot = New-Object System.Windows.Media.RotateTransform(0)
  $faceRot.CenterX = 120
  $faceRot.CenterY = 178
  $faceTr = New-Object System.Windows.Media.TranslateTransform
  $faceGrp = New-Object System.Windows.Media.TransformGroup
  [void]$faceGrp.Children.Add($faceScale)
  [void]$faceGrp.Children.Add($faceRot)
  [void]$faceGrp.Children.Add($faceTr)
  $face.RenderTransform = $faceGrp
  [void]$fx.Children.Add($face)
  $faceRot.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $bodyAngle.Clone())
  $faceTr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $tx.Clone())
  $faceTr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ty.Clone())
  $faceScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx.Clone())
  $faceScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy.Clone())
  $lid = New-Object System.Windows.Shapes.Ellipse
  $lid.Width = 11
  $lid.Height = 8
  $lid.Fill = New-PetBrush "#F4F0E5"
  $lid.Opacity = 0
  [System.Windows.Controls.Canvas]::SetLeft($lid, 109)
  [System.Windows.Controls.Canvas]::SetTop($lid, 54)
  [void]$face.Children.Add($lid)
  $lid.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $faceFade)
  $arcGeo = New-Object System.Windows.Media.PathGeometry
  $arcFig = New-Object System.Windows.Media.PathFigure
  $arcFig.StartPoint = New-Object System.Windows.Point(107, 57)
  $arcSeg = New-Object System.Windows.Media.QuadraticBezierSegment
  $arcSeg.Point1 = New-Object System.Windows.Point(114, 63)
  $arcSeg.Point2 = New-Object System.Windows.Point(123, 57)
  [void]$arcFig.Segments.Add($arcSeg)
  [void]$arcGeo.Figures.Add($arcFig)
  $arc = New-Object System.Windows.Shapes.Path
  $arc.Data = $arcGeo
  $arc.Stroke = New-PetBrush "#2B2A27"
  $arc.StrokeThickness = 1.4
  $arc.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
  $arc.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
  $arc.Opacity = 0
  [void]$face.Children.Add($arc)
  $arc.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $faceFade)
  $blushL = New-Object System.Windows.Shapes.Ellipse
  $blushL.Width = 13
  $blushL.Height = 6
  $blushL.Fill = New-PetBrush "#F6B7C6"
  $blushL.Opacity = 0
  [System.Windows.Controls.Canvas]::SetLeft($blushL, 82)
  [System.Windows.Controls.Canvas]::SetTop($blushL, 76)
  [void]$face.Children.Add($blushL)
  $blushL.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $faceFade)
  $blushR = New-Object System.Windows.Shapes.Ellipse
  $blushR.Width = 11
  $blushR.Height = 5
  $blushR.Fill = New-PetBrush "#F6B7C6"
  $blushR.Opacity = 0
  [System.Windows.Controls.Canvas]::SetLeft($blushR, 166)
  [System.Windows.Controls.Canvas]::SetTop($blushR, 76)
  [void]$face.Children.Add($blushR)
  $blushR.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $faceFade)
  # ---------- 5. 水流：从壶嘴尖端出发的抛物线 ----------
  $fig = New-Object System.Windows.Media.PathFigure
  $fig.StartPoint = $spout
  $seg = New-Object System.Windows.Media.QuadraticBezierSegment
  $seg.Point1 = $ctrl
  $seg.Point2 = $land
  [void]$fig.Segments.Add($seg)
  $geo = New-Object System.Windows.Media.PathGeometry
  [void]$geo.Figures.Add($fig)
  $grad = New-Object System.Windows.Media.LinearGradientBrush
  $grad.StartPoint = New-Object System.Windows.Point(0, 0)
  $grad.EndPoint = New-Object System.Windows.Point(0, 1)
  [void]$grad.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromRgb(169, 227, 246), 0.0)))
  [void]$grad.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromRgb(124, 199, 232), 0.55)))
  [void]$grad.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.Color]::FromRgb(222, 247, 255), 1.0)))
  $path = New-Object System.Windows.Shapes.Path
  $path.Data = $geo
  $path.Stroke = $grad
  $path.StrokeThickness = 5.0
  $path.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
  $path.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
  $path.StrokeLineJoin = [System.Windows.Media.PenLineJoin]::Round
  $path.Opacity = 0
  $path.IsHitTestVisible = $false
  [void]$fx.Children.Add($path)
  # 水流外圈一层半透明宽边，让水流在 0.5 倍窗口下也看得清
  $halo = New-Object System.Windows.Shapes.Path
  $halo.Data = $geo
  $halo.Stroke = $water
  $halo.StrokeThickness = 9.0
  $halo.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
  $halo.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
  $halo.Opacity = 0
  $halo.IsHitTestVisible = $false
  [void]$fx.Children.Add($halo)
  $haloFade = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $haloFade.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1750))
  [void]$haloFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
  [void]$haloFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(300))))
  [void]$haloFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.32, [TimeSpan]::FromMilliseconds(360))))
  [void]$haloFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.32, [TimeSpan]::FromMilliseconds(1560))))
  [void]$haloFade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(1680))))
  $halo.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $haloFade)
  $fade = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $fade.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1750))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(300))))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(360))))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(1560))))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(1680))))
  $path.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
  # 水流高光：虚线沿水流方向流动，看起来是"在流"
  $hl = New-Object System.Windows.Shapes.Path
  $hl.Data = $geo
  $hl.Stroke = $white
  $hl.StrokeThickness = 1.8
  $hl.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
  $hl.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
  $hl.Opacity = 0
  $hl.IsHitTestVisible = $false
  $hl.StrokeDashArray = New-Object System.Windows.Media.DoubleCollection
  [void]$hl.StrokeDashArray.Add(2.0)
  [void]$hl.StrokeDashArray.Add(3.0)
  [void]$fx.Children.Add($hl)
  $hl.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
  $dash = New-Object System.Windows.Media.Animation.DoubleAnimation
  $dash.From = 0
  $dash.To = -12
  $dash.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(420))
  $dash.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
  $hl.BeginAnimation([System.Windows.Shapes.Shape]::StrokeDashOffsetProperty, $dash)
  # ---------- 6. 密集水滴：沿同一条抛物线从壶嘴落向花盆 ----------
  $dropCount = 28
  for ($i = 0; $i -lt $dropCount; $i++) {
    $e = New-Object System.Windows.Shapes.Ellipse
    $e.Width = 2.4 + (Get-Random -Minimum 0 -Maximum 3)
    $e.Height = 5.0 + (Get-Random -Minimum 0 -Maximum 3)
    $e.Fill = if ($i % 3 -eq 0) { $white } else { $light }
    $e.Opacity = 0
    $e.IsHitTestVisible = $false
    [System.Windows.Controls.Canvas]::SetLeft($e, ($spout.X - $e.Width / 2 + (Get-Random -Minimum -1.5 -Maximum 1.6)))
    [System.Windows.Controls.Canvas]::SetTop($e, ($spout.Y - $e.Height / 2 + (Get-Random -Minimum -1.5 -Maximum 1.6)))
    [void]$fx.Children.Add($e)
    $tr = New-Object System.Windows.Media.TranslateTransform
    $e.RenderTransform = $tr
    $begin = 430 + $i * 42
    $dur = 400.0
    $dx = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dx.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($dur))
    $dy = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dy.Duration = $dx.Duration
    foreach ($t in @(0.0, 0.25, 0.5, 0.75, 1.0)) {
      $p = Get-BezierPoint $spout $ctrl $land $t
      $ms = $dur * $t
      [void]$dx.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(($p.X - $spout.X), [TimeSpan]::FromMilliseconds($ms))))
      [void]$dy.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(($p.Y - $spout.Y), [TimeSpan]::FromMilliseconds($ms))))
    }
    $dx.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $dy.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $dx)
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $dy)
    $da = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $da.Duration = $dx.Duration
    [void]$da.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
    [void]$da.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(60))))
    [void]$da.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(340))))
    [void]$da.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds($dur))))
    $da.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $e.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $da)
  }
  # ---------- 7. 落点：光晕 + 向四周飞溅的水花 + 扩散波纹 ----------
  $glow = New-Object System.Windows.Shapes.Ellipse
  $glow.Width = 20
  $glow.Height = 10
  $glow.Fill = New-PetBrush "#D9F4FF"
  $glow.Opacity = 0
  $glow.IsHitTestVisible = $false
  [System.Windows.Controls.Canvas]::SetLeft($glow, ($land.X - 10))
  [System.Windows.Controls.Canvas]::SetTop($glow, ($land.Y - 6))
  [void]$fx.Children.Add($glow)
  $ga = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $ga.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1400))
  [void]$ga.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
  [void]$ga.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(420))))
  [void]$ga.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.85, [TimeSpan]::FromMilliseconds(540))))
  [void]$ga.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.85, [TimeSpan]::FromMilliseconds(1450))))
  [void]$ga.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(1700))))
  $glow.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $ga)
  # 同心波纹
  for ($i = 0; $i -lt 5; $i++) {
    $ring = New-Object System.Windows.Shapes.Ellipse
    $ring.Width = 8
    $ring.Height = 4
    $ring.Stroke = if ($i % 2 -eq 0) { $light } else { $white }
    $ring.StrokeThickness = 1.4
    $ring.Opacity = 0
    $ring.IsHitTestVisible = $false
    $ring.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
    [System.Windows.Controls.Canvas]::SetLeft($ring, ($land.X - 4))
    [System.Windows.Controls.Canvas]::SetTop($ring, ($land.Y - 2))
    $rs = New-Object System.Windows.Media.ScaleTransform(1, 1)
    $ring.RenderTransform = $rs
    [void]$fx.Children.Add($ring)
    $begin = 560 + $i * 210
    $sx2 = New-Object System.Windows.Media.Animation.DoubleAnimation
    $sx2.From = 1
    $sx2.To = 4.4
    $sx2.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(400))
    $sx2.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $rs.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx2)
    $sy2 = New-Object System.Windows.Media.Animation.DoubleAnimation
    $sy2.From = 1
    $sy2.To = 2.6
    $sy2.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(400))
    $sy2.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $rs.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy2)
    $rf = New-Object System.Windows.Media.Animation.DoubleAnimation
    $rf.From = 0.85
    $rf.To = 0
    $rf.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(414))
    $rf.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $ring.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $rf)
  }
  # 向四周飞溅的水花粒子（先上抛再落回）
  for ($i = 0; $i -lt 16; $i++) {
    $d = New-Object System.Windows.Shapes.Ellipse
    $d.Width = 2 + (Get-Random -Minimum 0 -Maximum 3)
    $d.Height = 4 + (Get-Random -Minimum 0 -Maximum 3)
    $d.Fill = if ($i % 2 -eq 0) { $light } else { $white }
    $d.Opacity = 0
    $d.IsHitTestVisible = $false
    [System.Windows.Controls.Canvas]::SetLeft($d, ($land.X - $d.Width / 2 + (Get-Random -Minimum -5 -Maximum 6)))
    [System.Windows.Controls.Canvas]::SetTop($d, ($land.Y - $d.Height / 2))
    [void]$fx.Children.Add($d)
    $tr2 = New-Object System.Windows.Media.TranslateTransform
    $d.RenderTransform = $tr2
    $begin = 580 + $i * 55
    # 目标点夹在可视区域内（Root 260x340），避免飞出窗口被裁掉
    $sdx = [Math]::Max(-22, [Math]::Min(22, (Get-Random -Minimum -22 -Maximum 23)))
    $upY = [Math]::Max(-22, [Math]::Min(-7, (Get-Random -Minimum -22 -Maximum -6)))
    $dx2 = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dx2.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(340))
    [void]$dx2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
    [void]$dx2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame($sdx, [TimeSpan]::FromMilliseconds(340))))
    $dx2.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $tr2.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $dx2)
    $dy2 = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dy2.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(340))
    [void]$dy2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
    [void]$dy2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame($upY, [TimeSpan]::FromMilliseconds(110))))
    [void]$dy2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(6, [TimeSpan]::FromMilliseconds(340))))
    $dy2.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $tr2.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $dy2)
    $da2 = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $da2.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(340))
    [void]$da2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
    [void]$da2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(42))))
    [void]$da2.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(340))))
    $da2.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $d.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $da2)
  }
  # 落点细碎水雾
  for ($i = 0; $i -lt 10; $i++) {
    $m = New-Object System.Windows.Shapes.Ellipse
    $m.Width = 1.8
    $m.Height = 1.8
    $m.Fill = $white
    $m.Opacity = 0
    $m.IsHitTestVisible = $false
    [System.Windows.Controls.Canvas]::SetLeft($m, ($land.X - 1 + (Get-Random -Minimum -5 -Maximum 6)))
    [System.Windows.Controls.Canvas]::SetTop($m, ($land.Y - 1 + (Get-Random -Minimum -3 -Maximum 4)))
    [void]$fx.Children.Add($m)
    $tr3 = New-Object System.Windows.Media.TranslateTransform
    $m.RenderTransform = $tr3
    $begin = 570 + $i * 40
    $mdy = New-Object System.Windows.Media.Animation.DoubleAnimation
    $mdy.From = 0
    $mdy.To = -10
    $mdy.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(420))
    $mdy.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $tr3.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $mdy)
    $mda = New-Object System.Windows.Media.Animation.DoubleAnimation
    $mda.From = 0.9
    $mda.To = 0
    $mda.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(434))
    $mda.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $m.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $mda)
  }
  # ---------- 8. 头顶小星光（挂在表情层上，跟着身体一起前倾） ----------
  for ($i = 0; $i -lt 3; $i++) {
    $sp = New-Object System.Windows.Controls.TextBlock
    $sp.Text = "✦"
    $sp.FontSize = 10
    $sp.Foreground = New-PetBrush "#FFE38A"
    $sp.Opacity = 0
    $sp.IsHitTestVisible = $false
    [System.Windows.Controls.Canvas]::SetLeft($sp, 90 + (Get-Random -Minimum 0 -Maximum 100))
    [System.Windows.Controls.Canvas]::SetTop($sp, 40 + (Get-Random -Minimum 0 -Maximum 60))
    [void]$face.Children.Add($sp)
    $begin = 760 + $i * 260
    $sa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $sa.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(630))
    [void]$sa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
    [void]$sa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(126))))
    [void]$sa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(616))))
    $sa.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $sp.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $sa)
  }
  # ---------- 9. 卡片上的花轻轻一跳 ----------
  if ($script:FlowerCanvas) {
    $scale = New-Object System.Windows.Media.ScaleTransform(1, 1)
    $script:FlowerCanvas.RenderTransform = $scale
    $px = New-Object System.Windows.Media.Animation.DoubleAnimation
    $px.From = 1
    $px.To = 1.08
    $px.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(154))
    $px.AutoReverse = $true
    $px.BeginTime = [TimeSpan]::FromMilliseconds(490)
    $scale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $px)
    $py = New-Object System.Windows.Media.Animation.DoubleAnimation
    $py.From = 1
    $py.To = 1.08
    $py.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(154))
    $py.AutoReverse = $true
    $py.BeginTime = [TimeSpan]::FromMilliseconds(490)
    $scale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $py)
  }
  # FxLayer 在 XAML 里位于 CharacterHost / ComposeCard 之后，即盖在桌宠和卡片之上，
  # 所以水壶水流、水花、波纹都不会被卡片挡住；2.3s 后统一清场。
  $script:FxTimer.Stop()
  $script:FxTimer.Interval = [TimeSpan]::FromSeconds(2.3)
  $script:FxTimer.Start()
  Write-WaterLog "水流/水花/波纹已挂到 FxLayer，共 $($fx.Children.Count) 个元素；2.05s 后回到 idle"
}
try {
  Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Text;
public static class KanbanTone {
  public static void Write(string path, int[] midi, double noteDur, double tail) {
    int rate = 44100;
    int total = (int)(rate * (midi.Length * noteDur + tail));
    using (var fs = new FileStream(path, FileMode.Create))
    using (var w = new BinaryWriter(fs)) {
      w.Write(Encoding.ASCII.GetBytes("RIFF"));
      w.Write(36 + total * 2);
      w.Write(Encoding.ASCII.GetBytes("WAVEfmt "));
      w.Write(16);
      w.Write((short)1);
      w.Write((short)1);
      w.Write(rate);
      w.Write(rate * 2);
      w.Write((short)2);
      w.Write((short)16);
      w.Write(Encoding.ASCII.GetBytes("data"));
      w.Write(total * 2);
      for (int i = 0; i < total; i++) {
        double t = (double)i / rate, v = 0;
        for (int k = 0; k < midi.Length; k++) {
          double st = k * noteDur;
          if (t >= st && t < st + noteDur + 0.35) {
            double lt = t - st;
            double freq = 440.0 * Math.Pow(2, (midi[k] - 69) / 12.0);
            double env = Math.Min(1, lt / 0.004) * Math.Exp(-lt * 4.2);
            double tine = Math.Sin(2 * Math.PI * freq * lt)
                        + 0.30 * Math.Sin(2 * Math.PI * freq * 2.0 * lt) * Math.Exp(-lt * 6.5)
                        + 0.10 * Math.Sin(2 * Math.PI * freq * 3.0 * lt) * Math.Exp(-lt * 9.0);
            v += tine * env * 0.78;
          }
        }
        short s = (short)(Math.Max(-1, Math.Min(1, v * 0.22)) * 32767);
        w.Write(s);
      }
    }
  }
}
"@
  $phraseDir = Join-Path $env:TEMP "ShilvKanban"
  if (-not (Test-Path -LiteralPath $phraseDir)) { New-Item -ItemType Directory -Path $phraseDir | Out-Null }
  $phrases = @(
    @(60, 62, 64, 67, 69, 72),
    @(62, 64, 67, 69, 72, 74),
    @(64, 67, 69, 72, 74, 77)
  )
  $script:Wavs = @()
  for ($i = 0; $i -lt $phrases.Count; $i++) {
    $path = Join-Path $phraseDir ("phrase-" + $i + ".wav")
    [KanbanTone]::Write($path, $phrases[$i], 0.18, 0.45)
    $script:Wavs += $path
  }
  $script:Player = New-Object System.Media.SoundPlayer
  $noteMidi = @(60, 62, 64, 67, 69, 72, 74, 76, 79, 81)
  $script:NoteWavs = @()
  for ($i = 0; $i -lt $noteMidi.Count; $i++) {
    $notePath = Join-Path $phraseDir ("note-" + $i + ".wav")
    [KanbanTone]::Write($notePath, @($noteMidi[$i]), 0.42, 0.05)
    $script:NoteWavs += $notePath
  }
  $script:NotePlayer = New-Object System.Media.SoundPlayer
  $script:FlowerWavs = @()
  for ($i = 0; $i -lt $script:Flowers.Count; $i++) {
    $flowerPath = Join-Path $phraseDir ("flower-" + $i + ".wav")
    [KanbanTone]::Write($flowerPath, [int[]]$script:Flowers[$i].Notes, 0.22, 0.3)
    $script:FlowerWavs += $flowerPath
  }
  $script:FlowerPlayer = New-Object System.Media.SoundPlayer
  $script:MasterVolume = 0.65
  $script:AmbientKind = 'none'
  $script:AmbientWavs = @{}
  Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Text;
public static class KanbanAmbient {
  static void WriteWav(string path, short[] samples, int rate) {
    int total = samples.Length;
    using (var fs = new FileStream(path, FileMode.Create))
    using (var w = new BinaryWriter(fs)) {
      w.Write(Encoding.ASCII.GetBytes("RIFF"));
      w.Write(36 + total * 2);
      w.Write(Encoding.ASCII.GetBytes("WAVEfmt "));
      w.Write(16); w.Write((short)1); w.Write((short)1);
      w.Write(rate); w.Write(rate * 2); w.Write((short)2); w.Write((short)16);
      w.Write(Encoding.ASCII.GetBytes("data"));
      w.Write(total * 2);
      for (int i = 0; i < total; i++) w.Write(samples[i]);
    }
  }
  public static void WriteRain(string path, double sec) {
    int rate = 22050, n = (int)(rate * sec);
    var rnd = new Random(101);
    var buf = new short[n];
    double lp = 0, hpPrev = 0, prevX = 0;
    for (int i = 0; i < n; i++) {
      double white = rnd.NextDouble() * 2.0 - 1.0;
      lp = lp * 0.88 + white * 0.12;
      double hp = white - prevX + 0.85 * hpPrev;
      prevX = white; hpPrev = hp;
      double drop = (rnd.NextDouble() < 0.0022) ? (rnd.NextDouble() * 0.45) : 0.0;
      double s = lp * 0.45 + hp * 0.05 + drop;
      double fade = 1.0;
      if (i < 1100) fade = i / 1100.0;
      else if (i > n - 1100) fade = (n - i) / 1100.0;
      buf[i] = (short)(Math.Max(-1, Math.Min(1, s * 0.38 * fade)) * 32767);
    }
    WriteWav(path, buf, rate);
  }
  public static void WriteWind(string path, double sec) {
    int rate = 22050, n = (int)(rate * sec);
    var rnd = new Random(202);
    var buf = new short[n];
    double lp1 = 0, lp2 = 0;
    for (int i = 0; i < n; i++) {
      double t = (double)i / rate;
      double white = rnd.NextDouble() * 2.0 - 1.0;
      lp1 = lp1 * 0.965 + white * 0.035;
      lp2 = lp2 * 0.94 + lp1 * 0.06;
      double gust = 0.45 + 0.55 * (0.5 + 0.5 * Math.Sin(2 * Math.PI * t / sec * 2.0));
      double fade = 1.0;
      if (i < 1500) fade = i / 1500.0;
      else if (i > n - 1500) fade = (n - i) / 1500.0;
      buf[i] = (short)(Math.Max(-1, Math.Min(1, lp2 * gust * 1.4 * fade)) * 32767);
    }
    WriteWav(path, buf, rate);
  }
  public static void WriteCrickets(string path, double sec) {
    int rate = 22050, n = (int)(rate * sec);
    var rnd = new Random(303);
    var buf = new short[n];
    double lp = 0;
    for (int i = 0; i < n; i++) {
      double t = (double)i / rate;
      double white = rnd.NextDouble() * 2.0 - 1.0;
      lp = lp * 0.94 + white * 0.06;
      double cycle = t % 1.4;
      double chirp = 0.0;
      if (cycle < 0.48) {
        double pulse = Math.Sin(2 * Math.PI * 16.0 * cycle);
        double env = pulse > 0 ? Math.Pow(pulse, 0.5) : 0.0;
        chirp = Math.Sin(2 * Math.PI * 4250.0 * t) * env * 0.22;
      }
      double s = lp * 0.14 + chirp;
      double fade = 1.0;
      if (i < 1100) fade = i / 1100.0;
      else if (i > n - 1100) fade = (n - i) / 1100.0;
      buf[i] = (short)(Math.Max(-1, Math.Min(1, s * fade)) * 32767);
    }
    WriteWav(path, buf, rate);
  }
  public static void WriteWaterPour(string path, double sec) {
    int rate = 22050, n = (int)(rate * sec);
    var rnd = new Random(404);
    var buf = new short[n];
    double lp = 0, prevX = 0, hpPrev = 0;
    double dropPhase = 0, dropFreq = 1100;
    int dropRemain = 0;
    for (int i = 0; i < n; i++) {
      double t = (double)i / rate;
      double white = rnd.NextDouble() * 2.0 - 1.0;
      lp = lp * 0.85 + white * 0.15;
      double hp = lp - prevX + 0.72 * hpPrev;
      prevX = lp; hpPrev = hp;
      if (dropRemain <= 0 && rnd.NextDouble() < 0.0016) {
        dropRemain = 900; dropFreq = 850 + rnd.NextDouble() * 650; dropPhase = 0;
      }
      double blip = 0;
      if (dropRemain > 0) {
        dropPhase += 2 * Math.PI * dropFreq / rate;
        dropFreq *= 1.0005;
        blip = Math.Sin(dropPhase) * (dropRemain / 900.0) * 0.18;
        dropRemain--;
      }
      double env = Math.Min(1.0, t / 0.15) * Math.Min(1.0, (sec - t) / 0.25);
      double s = (hp * 0.55 + blip) * env;
      buf[i] = (short)(Math.Max(-1, Math.Min(1, s * 0.55)) * 32767);
    }
    WriteWav(path, buf, rate);
  }
  public static void WriteFertilize(string path, double sec) {
    int rate = 22050, n = (int)(rate * sec);
    var rnd = new Random(505);
    var buf = new short[n];
    double prevX = 0;
    int grain = 0;
    for (int i = 0; i < n; i++) {
      double t = (double)i / rate;
      double white = rnd.NextDouble() * 2.0 - 1.0;
      double hp = white - prevX; prevX = white;
      if (grain <= 0 && t > 0.08 && t < sec - 0.15 && rnd.NextDouble() < 0.0022) {
        grain = 260;
      }
      double s = 0;
      if (grain > 0) {
        s = hp * (grain / 260.0) * 0.35;
        grain--;
      }
      buf[i] = (short)(Math.Max(-1, Math.Min(1, s)) * 32767);
    }
    WriteWav(path, buf, rate);
  }
  public static void WriteFootstep(string path) {
    int rate = 22050, n = (int)(rate * 0.08);
    var rnd = new Random(606);
    var buf = new short[n];
    double lp = 0;
    for (int i = 0; i < n; i++) {
      double t = (double)i / rate;
      double white = rnd.NextDouble() * 2.0 - 1.0;
      lp = lp * 0.80 + white * 0.20;
      double thud = Math.Sin(2 * Math.PI * (115.0 - t * 650.0) * t) * Math.Exp(-t * 48.0);
      double env = Math.Exp(-t * 42.0);
      double s = (lp * 0.25 + thud * 0.35) * env;
      buf[i] = (short)(Math.Max(-1, Math.Min(1, s)) * 32767);
    }
    WriteWav(path, buf, rate);
  }
}
"@
  $rainPath = Join-Path $phraseDir "ambient-rain.wav"
  $windPath = Join-Path $phraseDir "ambient-wind.wav"
  $crickPath = Join-Path $phraseDir "ambient-crickets.wav"
  [KanbanAmbient]::WriteRain($rainPath, 5.5)
  [KanbanAmbient]::WriteWind($windPath, 6.0)
  [KanbanAmbient]::WriteCrickets($crickPath, 5.6)
  $script:AmbientWavs = @{ rain = $rainPath; wind = $windPath; crickets = $crickPath }
  $waterWav = Join-Path $phraseDir 'sfx-water.wav'
  [KanbanAmbient]::WriteWaterPour($waterWav, 1.6)
  $script:WaterSfxWav = $waterWav
  $fertWav = Join-Path $phraseDir 'sfx-fert.wav'
  [KanbanAmbient]::WriteFertilize($fertWav, 1.25)
  $script:FertSfxWav = $fertWav
  $stepWav = Join-Path $phraseDir 'sfx-step.wav'
  [KanbanAmbient]::WriteFootstep($stepWav)
  $script:StepSfxWav = $stepWav
  $script:StepPlayer = New-Object System.Windows.Media.MediaPlayer
  $script:StepPlayer.Volume = $script:MasterVolume
  $script:AmbientPlayer = New-Object System.Windows.Media.MediaPlayer
  $script:AmbientPlayer.Volume = $script:MasterVolume
  $script:AmbientPlayer.Add_MediaEnded({
    if ($script:AmbientKind -ne 'none') {
      $script:AmbientPlayer.Position = [TimeSpan]::Zero
      $script:AmbientPlayer.Play()
    }
  })
  $script:SfxPlayer = New-Object System.Windows.Media.MediaPlayer
  $script:SfxPlayer.Volume = $script:MasterVolume
} catch {
  $script:Player = $null
  $script:NotePlayer = $null
  $script:FlowerWavs = @()
  $script:FlowerPlayer = $null
}
function Invoke-Bloom {
  if ($script:AnimState -eq 'watering') {
    Write-WaterLog "Invoke-Bloom 跳过：正在浇水，避免清空水流特效层"
    return
  }
  $fx = $script:Fx
  if (-not $fx) { return }
  $fx.Children.Clear()
  $easeOut = New-Object System.Windows.Media.Animation.CubicEase
  $easeOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  $backOut = New-Object System.Windows.Media.Animation.BackEase
  $backOut.Amplitude = 0.5
  $backOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  for ($i = 0; $i -lt 14; $i++) {
    $dot = New-Object System.Windows.Shapes.Ellipse
    $dot.Width = 3.2; $dot.Height = 3.2
    if ($i % 2 -eq 0) { $dot.Fill = New-PetBrush "#F7A8BC" } else { $dot.Fill = New-PetBrush "#FFE38A" }
    $dot.Opacity = 0
    [System.Windows.Controls.Canvas]::SetLeft($dot, 188 + (Get-Random -Minimum 0 -Maximum 52))
    [System.Windows.Controls.Canvas]::SetTop($dot, 26 + (Get-Random -Minimum 0 -Maximum 58))
    [void]$fx.Children.Add($dot)
    $begin = 80 + (Get-Random -Minimum 0 -Maximum 220)
    $tr = New-Object System.Windows.Media.TranslateTransform
    $dot.RenderTransform = $tr
    $dx = New-Object System.Windows.Media.Animation.DoubleAnimation
    $dx.From = 0; $dx.To = (Get-Random -Minimum -18 -Maximum 19)
    $dx.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(820))
    $dx.BeginTime = [TimeSpan]::FromMilliseconds($begin); $dx.EasingFunction = $easeOut
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $dx)
    $dy = New-Object System.Windows.Media.Animation.DoubleAnimation
    $dy.From = 0; $dy.To = -16 - (Get-Random -Minimum 0 -Maximum 12)
    $dy.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(820))
    $dy.BeginTime = [TimeSpan]::FromMilliseconds($begin); $dy.EasingFunction = $easeOut
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $dy)
    $da = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $da.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1600))
    $k1 = New-Object System.Windows.Media.Animation.DiscreteDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds($begin))
    $k2 = New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds($begin + 180))
    $k3 = New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds($begin + 820))
    [void]$da.KeyFrames.Add($k1); [void]$da.KeyFrames.Add($k2); [void]$da.KeyFrames.Add($k3)
    $dot.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $da)
  }
  for ($i = 0; $i -lt 2; $i++) {
    $br = New-Object System.Windows.Shapes.Ellipse
    $br.Width = 8; $br.Height = 8
    $br.Stroke = New-PetBrush "#F7A8BC"; $br.StrokeThickness = 2
    $br.Opacity = 0.85
    $br.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
    [System.Windows.Controls.Canvas]::SetLeft($br, 208); [System.Windows.Controls.Canvas]::SetTop($br, 46)
    $bs = New-Object System.Windows.Media.ScaleTransform(1, 1)
    $br.RenderTransform = $bs
    [void]$fx.Children.Add($br)
    $begin = 120 + $i * 150
    $bx = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 3.6, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(620)))
    $bx.BeginTime = [TimeSpan]::FromMilliseconds($begin); $bx.EasingFunction = $easeOut
    $bs.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $bx)
    $by = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 3.6, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(620)))
    $by.BeginTime = [TimeSpan]::FromMilliseconds($begin); $by.EasingFunction = $easeOut
    $bs.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $by)
    $bf = New-Object System.Windows.Media.Animation.DoubleAnimation(0.85, 0, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(640)))
    $bf.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $br.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $bf)
  }
  if ($script:FlowerCanvas) {
    $scale = New-Object System.Windows.Media.ScaleTransform(1, 1)
    $script:FlowerCanvas.RenderTransform = $scale
    $px = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 1.16, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(240)))
    $px.AutoReverse = $true; $px.BeginTime = [TimeSpan]::FromMilliseconds(120); $px.EasingFunction = $backOut
    $scale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $px)
    $py = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 1.16, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(240)))
    $py.AutoReverse = $true; $py.BeginTime = [TimeSpan]::FromMilliseconds(120); $py.EasingFunction = $backOut
    $scale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $py)
  }
  $script:FxTimer.Stop()
  $script:FxTimer.Interval = [TimeSpan]::FromSeconds(2.0)
  $script:FxTimer.Start()
}
function Add-LiquidStream($spout, $ctrl, $land, [string]$mainColor, [string]$lightColor, [int]$lifeMs, [int]$count) {
  # 真实液流：壶嘴->落点二次贝塞尔 + 沿抛物线重力加速下落的水滴
  $fx = $script:Fx
  if (-not $fx) { return }
  $fig = New-Object System.Windows.Media.PathFigure
  $fig.StartPoint = $spout
  $seg = New-Object System.Windows.Media.QuadraticBezierSegment
  $seg.Point1 = $ctrl
  $seg.Point2 = $land
  [void]$fig.Segments.Add($seg)
  $geo = New-Object System.Windows.Media.PathGeometry
  [void]$geo.Figures.Add($fig)
  $path = New-Object System.Windows.Shapes.Path
  $path.Data = $geo
  $path.Stroke = New-PetBrush $mainColor
  $path.StrokeThickness = 2.4
  $path.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
  $path.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
  $path.IsHitTestVisible = $false
  $path.Opacity = 0
  $dash = New-Object System.Windows.Media.DoubleCollection
  [void]$dash.Add(2.2); [void]$dash.Add(1.3)
  $path.StrokeDashArray = $dash
  [void]$fx.Children.Add($path)
  $fade = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $fade.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($lifeMs))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.9, [TimeSpan]::FromMilliseconds(55))))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.9, [TimeSpan]::FromMilliseconds([Math]::Max(60, $lifeMs - 90)))))
  [void]$fade.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds($lifeMs))))
  $path.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
  $flow = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -9, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(240)))
  $flow.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
  $path.BeginAnimation([System.Windows.Shapes.Shape]::StrokeDashOffsetProperty, $flow)
  $dur = 280.0
  for ($i = 0; $i -lt $count; $i++) {
    $d = New-Object System.Windows.Shapes.Ellipse
    $d.Width = 2.4; $d.Height = 3.8
    $d.Fill = New-PetBrush $lightColor
    $d.Opacity = 0
    $d.IsHitTestVisible = $false
    [System.Windows.Controls.Canvas]::SetLeft($d, ($spout.X - 1.2))
    [System.Windows.Controls.Canvas]::SetTop($d, ($spout.Y - 1.9))
    [void]$fx.Children.Add($d)
    $tr = New-Object System.Windows.Media.TranslateTransform
    $d.RenderTransform = $tr
    $begin = [int]($i * [Math]::Max(30, ($lifeMs - 160)) / [Math]::Max(1, $count))
    $dx = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dx.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($dur))
    $dy = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dy.Duration = $dx.Duration
    foreach ($t in @(0.0, 0.25, 0.5, 0.75, 1.0)) {
      $p = Get-BezierPoint $spout $ctrl $land $t
      $ms = $dur * $t
      [void]$dx.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(($p.X - $spout.X), [TimeSpan]::FromMilliseconds($ms))))
      [void]$dy.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(($p.Y - $spout.Y), [TimeSpan]::FromMilliseconds($ms))))
    }
    $dx.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $dy.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $dx)
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $dy)
    $op = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $op.Duration = $dx.Duration
    $op.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(35))))
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(220))))
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds($dur))))
    $d.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $op)
  }
}
function Invoke-Fertilize {
  $fx = $script:Fx
  if (-not $fx) { return }
  $fx.Children.Clear()
  Set-AnimState 'fertilizing'
  if ($script:Kanban -and $script:FertBitmap) { $script:Kanban.Source = $script:FertBitmap }
  $script:FertilizeTimer.Stop()
  $script:FertilizeTimer.Start()
  if ($script:SfxPlayer -and $script:FertSfxWav) { try { $script:SfxPlayer.Open([Uri]$script:FertSfxWav); $script:SfxPlayer.Volume = $script:MasterVolume; $script:SfxPlayer.Play() } catch { } }
  $sine = New-Object System.Windows.Media.Animation.SineEase
  $sine.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  $easeIn = New-Object System.Windows.Media.Animation.QuadraticEase
  $easeIn.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseIn
  $easeOut = New-Object System.Windows.Media.Animation.QuadraticEase
  $easeOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  # 撒肥姿态微晃：身体前倾 -1.5° 并伴随手腕轻抖撒粒
  $rot = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $rot.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1400))
  foreach ($pair in @(@(0.0,0), @(-1.8,220), @(-0.8,440), @(-2.0,680), @(-0.9,920), @(-1.6,1120), @(0.0,1400))) {
    [void]$rot.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$pair[0], [TimeSpan]::FromMilliseconds([double]$pair[1]), $sine)))
  }
  $rot.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
  $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $rot)
  # 指尖撒出颗粒起点（fertilize.png 300x300 中 (62,172) -> Root 约 (59.6, 229.6)）
  $handX = $script:PetOriginX + 62.0 * $script:PetScale
  $handY = $script:PetOriginY + 172.0 * $script:PetScale
  $landX = $script:PotLandX
  $landY = $script:PotLandY
  # 18 颗真实肥料颗粒：受重力加速下落 + 触土弹跳 + 渗入土壤
  for ($i = 0; $i -lt 18; $i++) {
    $pellet = New-Object System.Windows.Shapes.Ellipse
    $sz = 2.4 + ((Get-Random -Minimum 0 -Maximum 14) / 10.0)
    $pellet.Width = $sz; $pellet.Height = $sz
    $pellet.Fill = if ($i % 3 -eq 0) { New-PetBrush "#EDE4D3" } else { New-PetBrush "#F7F1E5" }
    $pellet.Stroke = New-PetBrush "#B8A98E"
    $pellet.StrokeThickness = 0.5
    $pellet.Opacity = 0
    $pellet.IsHitTestVisible = $false
    $sx = $handX + (Get-Random -Minimum -5 -Maximum 6)
    $sy = $handY + (Get-Random -Minimum -3 -Maximum 4)
    [System.Windows.Controls.Canvas]::SetLeft($pellet, $sx)
    [System.Windows.Controls.Canvas]::SetTop($pellet, $sy)
    $tr = New-Object System.Windows.Media.TranslateTransform
    $pellet.RenderTransform = $tr
    [void]$fx.Children.Add($pellet)
    $begin = 110 + $i * 52
    $drop = $landY - $sy + (Get-Random -Minimum -2 -Maximum 3)
    $dxToPot = ($landX - $sx) + (Get-Random -Minimum -9 -Maximum 10)
    $bounceH = -(3.0 + (Get-Random -Minimum 0 -Maximum 4))
    $ax = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $ax.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(680))
    $ax.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    [void]$ax.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$ax.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(($dxToPot * 0.85), [TimeSpan]::FromMilliseconds(420), $easeOut)))
    [void]$ax.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($dxToPot, [TimeSpan]::FromMilliseconds(600), $easeOut)))
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $ax)
    $ay = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $ay.Duration = $ax.Duration
    $ay.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    [void]$ay.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$ay.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($drop, [TimeSpan]::FromMilliseconds(420), $easeIn)))
    [void]$ay.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(($drop + $bounceH), [TimeSpan]::FromMilliseconds(510), $easeOut)))
    [void]$ay.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($drop, [TimeSpan]::FromMilliseconds(600), $easeIn)))
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
    $op = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $op.Duration = $ax.Duration
    $op.BeginTime = [TimeSpan]::FromMilliseconds($begin)
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.96, [TimeSpan]::FromMilliseconds(35))))
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.92, [TimeSpan]::FromMilliseconds(540))))
    [void]$op.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(680))))
    $pellet.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $op)
  }
  # 落点土壤微光扩散（养分渗入）
  $wet = New-Object System.Windows.Shapes.Ellipse
  $wet.Width = 14; $wet.Height = 4.5
  $wet.Fill = New-PetBrush "#7A623B"
  $wet.Opacity = 0; $wet.IsHitTestVisible = $false
  [System.Windows.Controls.Canvas]::SetLeft($wet, ($landX - 7))
  [System.Windows.Controls.Canvas]::SetTop($wet, ($landY - 2.2))
  $wetScale = New-Object System.Windows.Media.ScaleTransform(0.6, 1.0)
  $wet.RenderTransform = $wetScale
  $wet.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
  [void]$fx.Children.Add($wet)
  $wetOp = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $wetOp.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1400))
  [void]$wetOp.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(380))))
  [void]$wetOp.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.55, [TimeSpan]::FromMilliseconds(620))))
  [void]$wetOp.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(1400))))
  $wet.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $wetOp)
  $wetSx = New-Object System.Windows.Media.Animation.DoubleAnimation(0.6, 1.35, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(780)))
  $wetSx.BeginTime = [TimeSpan]::FromMilliseconds(380); $wetSx.EasingFunction = $easeOut
  $wetScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $wetSx)
  $script:FxTimer.Stop()
  $script:FxTimer.Interval = [TimeSpan]::FromSeconds(1.85)
  $script:FxTimer.Start()
}
function Invoke-PlantPulse {
  # 肥起效了：植株从根部往上自然弹起再回稳（植物韧性回弹）
  $backOut = New-Object System.Windows.Media.Animation.BackEase
  $backOut.Amplitude = 0.45
  $backOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
  $easeInOut = New-Object System.Windows.Media.Animation.CubicEase
  $easeInOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  foreach ($sc in @($script:PotPlantScale, $script:CardPlantScale)) {
    if (-not $sc) { continue }
    $a = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $a.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(560))
    [void]$a.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$a.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.13, [TimeSpan]::FromMilliseconds(230), $easeInOut)))
    [void]$a.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(560), $backOut)))
    $a.BeginTime = [TimeSpan]::FromMilliseconds(420)
    $sc.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $a)
  }
}
$script:Switching = $false
$script:SwitchTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:SwitchTimer.Interval = [TimeSpan]::FromMilliseconds(520)
$script:SwitchTimer.Add_Tick({
  $script:SwitchTimer.Stop()
  $script:FlowerIndex = ($script:FlowerIndex + 1) % $script:Flowers.Count
  Show-Flower
  Save-Garden
  Invoke-PlantGrow
  Play-Flower -NoHop
  $script:Switching = $false
  Invoke-PendingWater
})
function Invoke-PetalBurst {
  # 老花谢了：花瓣在空气中左右摇曳飘荡（flutter），随摇摆倾角旋转并缓缓落回土面
  $fx = $script:Fx
  if (-not $fx) { return }
  $f = $script:Flowers[$script:FlowerIndex]
  if (-not $f) { return }
  $color = $f.Color
  $soilY = 316.0
  $sine = New-Object System.Windows.Media.Animation.SineEase
  $sine.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
  $easeIn = New-Object System.Windows.Media.Animation.QuadraticEase
  $easeIn.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseIn
  for ($i = 0; $i -lt 8; $i++) {
    $p = New-Object System.Windows.Shapes.Ellipse
    $w = 3.0 + ((Get-Random -Minimum 0 -Maximum 22) / 10.0)
    $p.Width = $w
    $p.Height = $w * 0.62
    $p.Fill = New-PetBrush $color
    $p.Opacity = 0.92
    $p.IsHitTestVisible = $false
    $sx = 28.0 + (Get-Random -Minimum 0 -Maximum 18)
    $sy = 264.0 + (Get-Random -Minimum 0 -Maximum 18)
    [System.Windows.Controls.Canvas]::SetLeft($p, $sx)
    [System.Windows.Controls.Canvas]::SetTop($p, $sy)
    [void]$fx.Children.Add($p)
    $tg = New-Object System.Windows.Media.TransformGroup
    $st = New-Object System.Windows.Media.ScaleTransform(1.0, 1.0)
    $rt = New-Object System.Windows.Media.RotateTransform(0.0)
    $tr = New-Object System.Windows.Media.TranslateTransform
    $tg.Children.Add($st) | Out-Null
    $tg.Children.Add($rt) | Out-Null
    $tg.Children.Add($tr) | Out-Null
    $p.RenderTransform = $tg
    $p.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
    $dir = if (($i % 2) -eq 0) { 1.0 } else { -1.0 }
    $drift = $dir * (10.0 + (Get-Random -Minimum 0 -Maximum 14))
    $swayAmp = 7.0 + (Get-Random -Minimum 0 -Maximum 6)
    # 横向飘荡：左右摇曳着飘向落点
    $dx = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dx.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(950))
    [void]$dx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$dx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(($drift * 0.35 + $dir * $swayAmp), [TimeSpan]::FromMilliseconds(260), $sine)))
    [void]$dx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(($drift * 0.70 - $dir * $swayAmp * 0.75), [TimeSpan]::FromMilliseconds(560), $sine)))
    [void]$dx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($drift, [TimeSpan]::FromMilliseconds(840), $sine)))
    [void]$dx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($drift, [TimeSpan]::FromMilliseconds(950))))
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $dx)
    # 摇摆倾角与轻微翻面感
    $ra = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $ra.Duration = $dx.Duration
    [void]$ra.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$ra.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(($dir * 26.0), [TimeSpan]::FromMilliseconds(260), $sine)))
    [void]$ra.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame((-$dir * 22.0), [TimeSpan]::FromMilliseconds(560), $sine)))
    [void]$ra.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(($dir * 6.0), [TimeSpan]::FromMilliseconds(840), $sine)))
    $rt.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $ra)
    $sa = New-Object System.Windows.Media.Animation.DoubleAnimation(1.0, 0.55, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(280)))
    $sa.AutoReverse = $true; $sa.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
    $st.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sa)
    # 垂直下落：先被微风轻托，再在重力下趋近终端速度落到土面停住
    $drop = $soilY - $sy
    $lift = -3.0 - (Get-Random -Minimum 0 -Maximum 4)
    $dy = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $dy.Duration = $dx.Duration
    [void]$dy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$dy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($lift, [TimeSpan]::FromMilliseconds(160), $sine)))
    [void]$dy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($drop, [TimeSpan]::FromMilliseconds(840), $easeIn)))
    [void]$dy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame($drop, [TimeSpan]::FromMilliseconds(950))))
    $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $dy)
    $op = New-Object System.Windows.Media.Animation.DoubleAnimation(0.92, 0.0, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(260)))
    $op.BeginTime = [TimeSpan]::FromMilliseconds(690)
    $p.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $op)
  }
  $script:FxTimer.Stop()
  $script:FxTimer.Interval = [TimeSpan]::FromSeconds(1.45)
  $script:FxTimer.Start()
}
function Invoke-Lean {
  # 只俯身看花盆：1.8°，不跳、不转花盆；结束用 Stop 清掉，避免影响下一次浇水
  if (-not $script:HostRotate) { return }
  $rot = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $rot.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1000))
  [void]$rot.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
  [void]$rot.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(1.8, [TimeSpan]::FromMilliseconds(260))))
  [void]$rot.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(1.8, [TimeSpan]::FromMilliseconds(760))))
  [void]$rot.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(1000))))
  $rot.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
  $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $rot)
  $ty = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
  $ty.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1000))
  [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
  [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(-1.0, [TimeSpan]::FromMilliseconds(260))))
  [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(-1.0, [TimeSpan]::FromMilliseconds(760))))
  [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(1000))))
  $ty.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
  $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ty)
}
function Set-MasterVolume([double]$vol) {
  $v = [Math]::Max(0.0, [Math]::Min(1.0, $vol))
  $script:MasterVolume = $v
  if ($script:AmbientPlayer) { try { $script:AmbientPlayer.Volume = $v } catch { } }
  if ($script:SfxPlayer) { try { $script:SfxPlayer.Volume = $v } catch { } }
  if ($script:StepPlayer) { try { $script:StepPlayer.Volume = $v } catch { } }
}
function Set-AmbientSound([string]$kind) {
  $script:AmbientKind = $kind
  if (-not $script:AmbientPlayer) { return }
  try {
    $script:AmbientPlayer.Stop()
    if ($kind -eq 'none' -or -not $script:AmbientWavs.ContainsKey($kind)) { return }
    $script:AmbientPlayer.Open([Uri]$script:AmbientWavs[$kind])
    $script:AmbientPlayer.Volume = $script:MasterVolume
    $script:AmbientPlayer.Play()
  } catch { }
}
# ===== 姿态动作：伸懒腰 / 打哈欠 / 追蝴蝶 / 早晚问候 + 追随鼠标 =====
$script:PoseBitmaps = @{}
foreach ($pn in @('stretch', 'yawn', 'butterfly', 'morning', 'night')) {
  try {
    $pp = Join-Path $PSScriptRoot ($pn + '.png')
    if (-not (Test-Path -LiteralPath $pp)) {
      $pp = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ('..\' + $pn + '.png')))
    }
    if (-not (Test-Path -LiteralPath $pp) -and $root) {
      $pp = Join-Path $root ($pn + '.png')
    }
    if (Test-Path -LiteralPath $pp) {
      $bytes = [System.IO.File]::ReadAllBytes($pp)
      $ms = New-Object System.IO.MemoryStream(,$bytes)
      $pb = New-Object System.Windows.Media.Imaging.BitmapImage
      $pb.BeginInit()
      $pb.CacheOption = [System.Windows.Media.BitmapCacheOption]::OnLoad
      $pb.StreamSource = $ms
      $pb.EndInit()
      $pb.Freeze()
      $ms.Dispose()
      $script:PoseBitmaps[$pn] = $pb
    }
  } catch { }
}
$script:PoseTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:PoseTimer.Interval = [TimeSpan]::FromMilliseconds(3000)
$script:PoseTimer.Add_Tick({
  $script:PoseTimer.Stop()
  if ($script:Kanban -and $script:KanbanIdleBitmap) { $script:Kanban.Source = $script:KanbanIdleBitmap }
  if ($script:AnimState -eq 'posing') { Set-AnimState 'idle' }
  Invoke-PendingWater
})
function Prepare-ManualPose {
  if ($script:Walk.Enabled) { Stop-Walk }
  if ($script:PoseTimer) { $script:PoseTimer.Stop() }
  if ($script:HopTimer) { $script:HopTimer.Stop() }
  if ($script:FertilizeTimer) { $script:FertilizeTimer.Stop() }
  if ($script:AnimState -eq 'watering') {
    try { Stop-WaterFrames } catch { }
    try { Stop-RigWater } catch { }
  }
  $script:Switching = $false
  if ($script:AnimState -ne 'idle') { Set-AnimState 'idle' }
  if ($script:RigHost) { $script:RigHost.Visibility = [System.Windows.Visibility]::Collapsed }
  if ($script:Kanban) { $script:Kanban.Visibility = [System.Windows.Visibility]::Visible }
  if ($script:KanbanFlip) { $script:KanbanFlip.ScaleX = 1.0 }
}
function Invoke-Stretch {
  try {
    Prepare-ManualPose
    Set-AnimState 'posing'
    if ($script:PoseBitmaps.ContainsKey('stretch')) { $script:Kanban.Source = $script:PoseBitmaps['stretch'] }
    $script:PoseTimer.Interval = [TimeSpan]::FromMilliseconds(3000)
    $script:PoseTimer.Stop(); $script:PoseTimer.Start()
    $backOut = New-Object System.Windows.Media.Animation.BackEase
    $backOut.Amplitude = 0.45; $backOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
    $sy = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $sy.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1600))
    [void]$sy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$sy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.09, [TimeSpan]::FromMilliseconds(450), $backOut)))
    [void]$sy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.06, [TimeSpan]::FromMilliseconds(1100))))
    [void]$sy.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(1600), $backOut)))
    $sy.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $sy)
    $sx = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $sx.Duration = $sy.Duration
    [void]$sx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(0))))
    [void]$sx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(450), $backOut)))
    [void]$sx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(1.0, [TimeSpan]::FromMilliseconds(1600), $backOut)))
    $sx.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $script:HostScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $sx)
    if ($script:Fx) {
      $script:Fx.Children.Clear()
      for ($si = 0; $si -lt 4; $si++) {
        $sp = New-Object System.Windows.Controls.TextBlock
        $sp.Text = "✦"; $sp.FontSize = 10 + ($si % 2) * 3
        $sp.Foreground = New-PetBrush "#E7B95D"; $sp.Opacity = 0; $sp.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($sp, 74 + $si * 36)
        [System.Windows.Controls.Canvas]::SetTop($sp, 148 - ($si % 2) * 18)
        $str = New-Object System.Windows.Media.TranslateTransform; $sp.RenderTransform = $str
        [void]$script:Fx.Children.Add($sp)
        $sya = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -22, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1100)))
        $sya.BeginTime = [TimeSpan]::FromMilliseconds(180 + $si * 120)
        $str.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $sya)
        $soa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
        $soa.Duration = $sya.Duration; $soa.BeginTime = $sya.BeginTime
        [void]$soa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
        [void]$soa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(260))))
        [void]$soa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(1100))))
        $sp.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $soa)
      }
      $script:FxTimer.Stop(); $script:FxTimer.Interval = [TimeSpan]::FromSeconds(1.8); $script:FxTimer.Start()
    }
    Show-Bubble "呼——伸个大懒腰，筋骨都舒展开了。" 3.0
  } catch {
    Set-AnimState 'idle'
  }
}
function Invoke-Yawn {
  try {
    Prepare-ManualPose
    Set-AnimState 'posing'
    if ($script:PoseBitmaps.ContainsKey('yawn')) { $script:Kanban.Source = $script:PoseBitmaps['yawn'] }
    $script:PoseTimer.Interval = [TimeSpan]::FromMilliseconds(3000)
    $script:PoseTimer.Stop(); $script:PoseTimer.Start()
    $sine = New-Object System.Windows.Media.Animation.SineEase
    $sine.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
    $rot = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $rot.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1900))
    foreach ($pair in @(@(0.0,0), @(-2.8,450), @(1.8,1150), @(0.0,1900))) {
      [void]$rot.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$pair[0], [TimeSpan]::FromMilliseconds([double]$pair[1]), $sine)))
    }
    $rot.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $rot)
    if ($script:Fx) {
      $script:Fx.Children.Clear()
      for ($i = 0; $i -lt 3; $i++) {
        $z = New-Object System.Windows.Controls.TextBlock
        $z.Text = if ($i -eq 1) { "Z" } else { "z" }
        $z.FontSize = 11 + $i * 2; $z.FontWeight = [System.Windows.FontWeights]::Bold
        $z.Foreground = New-PetBrush "#7A8FA6"; $z.Opacity = 0; $z.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($z, 178 + $i * 10)
        [System.Windows.Controls.Canvas]::SetTop($z, 134 - $i * 8)
        $tr = New-Object System.Windows.Media.TranslateTransform; $z.RenderTransform = $tr
        [void]$script:Fx.Children.Add($z)
        $ya = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -34, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1400)))
        $ya.BeginTime = [TimeSpan]::FromMilliseconds(220 + $i * 220)
        $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ya)
        $oa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
        $oa.Duration = $ya.Duration; $oa.BeginTime = $ya.BeginTime
        [void]$oa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
        [void]$oa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.85, [TimeSpan]::FromMilliseconds(260))))
        [void]$oa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(1400))))
        $z.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $oa)
      }
      $script:FxTimer.Stop(); $script:FxTimer.Interval = [TimeSpan]::FromSeconds(2.0); $script:FxTimer.Start()
    }
    Show-Bubble "哈啊……有点犯困了呢。" 3.0
  } catch {
    Set-AnimState 'idle'
  }
}
function Invoke-Butterfly {
  try {
    Prepare-ManualPose
    Set-AnimState 'posing'
    if ($script:PoseBitmaps.ContainsKey('butterfly')) { $script:Kanban.Source = $script:PoseBitmaps['butterfly'] }
    $script:PoseTimer.Interval = [TimeSpan]::FromMilliseconds(3000)
    $script:PoseTimer.Stop(); $script:PoseTimer.Start()
    $sine = New-Object System.Windows.Media.Animation.SineEase
    $sine.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
    $tx = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $tx.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1850))
    foreach ($pair in @(@(0,0), @(9,420), @(3,920), @(10,1380), @(0,1850))) {
      [void]$tx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$pair[0], [TimeSpan]::FromMilliseconds([double]$pair[1]), $sine)))
    }
    $tx.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $tx)
    $ty = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $ty.Duration = $tx.Duration
    foreach ($pair in @(@(0,0), @(-8,420), @(-2,920), @(-9,1380), @(0,1850))) {
      [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$pair[0], [TimeSpan]::FromMilliseconds([double]$pair[1]), $sine)))
    }
    $ty.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ty)
    if ($script:Fx) {
      $script:Fx.Children.Clear()
      $bf = New-Object System.Windows.Shapes.Path
      $bf.Data = [System.Windows.Media.Geometry]::Parse("M 0,6 C -7,-2 -10,8 -2,10 C -9,13 -5,20 0,13 C 5,20 9,13 2,10 C 10,8 7,-2 0,6 Z")
      $bf.Fill = New-PetBrush "#F3B65B"
      $bf.Stroke = New-PetBrush "#8A5D2A"
      $bf.StrokeThickness = 0.8
      $bf.IsHitTestVisible = $false
      [System.Windows.Controls.Canvas]::SetLeft($bf, 182)
      [System.Windows.Controls.Canvas]::SetTop($bf, 132)
      $btr = New-Object System.Windows.Media.TranslateTransform
      $bf.RenderTransform = $btr
      [void]$script:Fx.Children.Add($bf)
      $bx = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
      $bx.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1850))
      foreach ($p in @(@(0,0), @(18,450), @(-12,950), @(24,1450), @(4,1850))) {
        [void]$bx.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$p[0], [TimeSpan]::FromMilliseconds([double]$p[1]), $sine)))
      }
      $by = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
      $by.Duration = $bx.Duration
      foreach ($p in @(@(0,0), @(-18,450), @(-6,950), @(-26,1450), @(-12,1850))) {
        [void]$by.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$p[0], [TimeSpan]::FromMilliseconds([double]$p[1]), $sine)))
      }
      $btr.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $bx)
      $btr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $by)
      $script:FxTimer.Stop(); $script:FxTimer.Interval = [TimeSpan]::FromSeconds(2.0); $script:FxTimer.Start()
    }
    Show-Bubble "呀，有只小蝴蝶飞过去啦！" 3.0
  } catch {
    Set-AnimState 'idle'
  }
}
$script:LookAtMouseEnabled = $true
$script:WindowAwareEnabled = $true
$script:LastFgKind = 'other'
$script:BrowserLines = @(
  "在逛网页吗？看久了记得让眼睛歇一歇。",
  "看到喜欢的花，也可以带回院子里。",
  "网页翻累了，点我听一小段五声音阶。"
)
$script:EditorLines = @(
  "在写代码呀？我安静守在旁边，不打扰你。",
  "写完这一段，要不要给花浇点水？",
  "代码报错别急，喝口水再看看。"
)
$script:LookTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:LookTimer.Interval = [TimeSpan]::FromMilliseconds(40)
$script:LookTimer.Add_Tick({
  # 只在「静止画稿」上画矢量眼珠：走路帧/浇水帧/姿势图都自带眼睛，叠层会双影
  $idleArt = $true
  try {
    if ($script:Kanban -and $script:Kanban.Source) {
      $src = $script:Kanban.Source
      $others = @()
      if ($script:WalkFrames) { $others += $script:WalkFrames }
      if ($script:WaterFrames) { $others += $script:WaterFrames }
      if ($script:PoseBitmaps) { $others += @($script:PoseBitmaps.Values) }
      if ($script:FertBitmap) { $others += $script:FertBitmap }
      foreach ($s in $others) {
        if ($s -and [object]::ReferenceEquals($s, $src)) { $idleArt = $false; break }
      }
    }
  } catch { $idleArt = $true }
  # posing 期间源图会临时换成姿势图（自带眼睛），换回静止画稿的那几帧也要有眼珠
  if (-not $idleArt -or ($script:AnimState -ne 'idle' -and $script:AnimState -ne 'posing')) {
    if ($script:EyeLayer) { $script:EyeLayer.Visibility = [System.Windows.Visibility]::Collapsed }
    return
  }
  if (-not $script:LookAtMouseEnabled) {
    # 不追随鼠标时也给一只静止的眼珠，画稿原眼珠已经抹掉，不能再藏
    if ($script:EyeLayer) { $script:EyeLayer.Visibility = [System.Windows.Visibility]::Visible }
    return
  }
  try {
    $pt = New-Object PetWindows+POINT
    if ([PetWindows]::GetCursorPos([ref]$pt)) {
      $cx = $script:Window.Left + 60.0
      $cy = $script:Window.Top + 95.0
      $dx = [Math]::Max(-1.0, [Math]::Min(1.0, ($pt.X - $cx) / 220.0))
      $dy = [Math]::Max(-1.0, [Math]::Min(1.0, ($pt.Y - $cy) / 220.0))
      if ($script:KanbanFlip -and $script:KanbanFlip.ScaleX -ne 1.0) { $script:KanbanFlip.ScaleX = 1.0 }
      $script:HostRotate.Angle = $script:HostRotate.Angle * 0.78 + ($dx * 4.5) * 0.22
      $script:HostTranslate.X = $script:HostTranslate.X * 0.78 + ($dx * 2.8) * 0.22
      $script:HostTranslate.Y = $script:HostTranslate.Y * 0.78 + ($dy * 2.0) * 0.22
      if ($script:EyeLayer -and $script:EyePupilTrans) {
        $script:EyeLayer.Visibility = [System.Windows.Visibility]::Visible
        $script:EyePupilTrans.X = $script:EyePupilTrans.X * 0.70 + ($dx * 1.6) * 0.30
        $script:EyePupilTrans.Y = $script:EyePupilTrans.Y * 0.70 + ($dy * 1.4) * 0.30
      }
    }
  } catch { }
})
$script:LookTimer.Start()
$script:MorningLines = @(
  "早上好！端杯热茶，今天也要元气满满。",
  "早安呀，花瓣上还有露水呢。",
  "新的一天，先给花浇点水还是听一首歌？"
)
$script:NightLines = @(
  "晚上好，忙了一天，记得早点休息。",
  "夜深了，花儿也准备睡去啦。",
  "晚安，明天我再陪你看花。",
  "夜风轻轻吹，记得给眼睛和肩颈放个假。",
  "月光洒在花盆上，今天辛苦啦。"
)
function Invoke-Morning {
  try {
    Prepare-ManualPose
    Set-AnimState 'posing'
    if ($script:PoseBitmaps.ContainsKey('morning')) { $script:Kanban.Source = $script:PoseBitmaps['morning'] }
    $script:PoseTimer.Interval = [TimeSpan]::FromMilliseconds(3800)
    $script:PoseTimer.Stop(); $script:PoseTimer.Start()
    $backOut = New-Object System.Windows.Media.Animation.BackEase
    $backOut.Amplitude = 0.45; $backOut.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
    $ty = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $ty.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(900))
    [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(0))))
    [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(-10, [TimeSpan]::FromMilliseconds(260), $backOut)))
    [void]$ty.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame(0, [TimeSpan]::FromMilliseconds(560), $backOut)))
    $ty.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $script:HostTranslate.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ty)
    if ($script:Fx) {
      $script:Fx.Children.Clear()
      for ($mi = 0; $mi -lt 5; $mi++) {
        $sun = New-Object System.Windows.Controls.TextBlock
        $sun.Text = if ($mi -eq 2) { "☀" } else { "✦" }
        $sun.FontSize = if ($mi -eq 2) { 16 } else { 11 }
        $sun.Foreground = New-PetBrush "#F3B65B"; $sun.Opacity = 0; $sun.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($sun, 66 + $mi * 32)
        [System.Windows.Controls.Canvas]::SetTop($sun, 132 - ($mi % 2) * 14)
        $mtr = New-Object System.Windows.Media.TranslateTransform; $sun.RenderTransform = $mtr
        [void]$script:Fx.Children.Add($sun)
        $mya = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -26, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1400)))
        $mya.BeginTime = [TimeSpan]::FromMilliseconds(120 + $mi * 110)
        $mtr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $mya)
        $moa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
        $moa.Duration = $mya.Duration; $moa.BeginTime = $mya.BeginTime
        [void]$moa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
        [void]$moa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.95, [TimeSpan]::FromMilliseconds(280))))
        [void]$moa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(1400))))
        $sun.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $moa)
      }
      $script:FxTimer.Stop(); $script:FxTimer.Interval = [TimeSpan]::FromSeconds(2.1); $script:FxTimer.Start()
    }
    Show-Bubble ($script:MorningLines[(Get-Random -Maximum $script:MorningLines.Count)]) 3.8
  } catch {
    Set-AnimState 'idle'
  }
}
function Invoke-Night {
  try {
    Prepare-ManualPose
    Set-AnimState 'posing'
    if ($script:PoseBitmaps.ContainsKey('night')) { $script:Kanban.Source = $script:PoseBitmaps['night'] }
    $script:PoseTimer.Interval = [TimeSpan]::FromMilliseconds(4000)
    $script:PoseTimer.Stop(); $script:PoseTimer.Start()
    $sine = New-Object System.Windows.Media.Animation.SineEase
    $sine.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseInOut
    $rot = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $rot.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(2200))
    foreach ($pair in @(@(0.0,0), @(-2.2,650), @(1.6,1450), @(0.0,2200))) {
      [void]$rot.KeyFrames.Add((New-Object System.Windows.Media.Animation.EasingDoubleKeyFrame([double]$pair[0], [TimeSpan]::FromMilliseconds([double]$pair[1]), $sine)))
    }
    $rot.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $script:HostRotate.BeginAnimation([System.Windows.Media.RotateTransform]::AngleProperty, $rot)
    if ($script:Fx) {
      $script:Fx.Children.Clear()
      for ($i = 0; $i -lt 3; $i++) {
        $z = New-Object System.Windows.Controls.TextBlock
        $z.Text = if ($i -eq 1) { "Z" } else { "z" }
        $z.FontSize = 11 + $i * 2; $z.FontWeight = [System.Windows.FontWeights]::Bold
        $z.Foreground = New-PetBrush "#7A8FA6"; $z.Opacity = 0; $z.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($z, 182 + $i * 10)
        [System.Windows.Controls.Canvas]::SetTop($z, 128 - $i * 8)
        $tr = New-Object System.Windows.Media.TranslateTransform; $z.RenderTransform = $tr
        [void]$script:Fx.Children.Add($z)
        $ya = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -32, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1600)))
        $ya.BeginTime = [TimeSpan]::FromMilliseconds(200 + $i * 260)
        $tr.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ya)
        $oa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
        $oa.Duration = $ya.Duration; $oa.BeginTime = $ya.BeginTime
        [void]$oa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
        [void]$oa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.88, [TimeSpan]::FromMilliseconds(280))))
        [void]$oa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(1600))))
        $z.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $oa)
      }
            for ($si = 0; $si -lt 3; $si++) {
        $st = New-Object System.Windows.Controls.TextBlock
        $st.Text = if ($si -eq 0) { "🌙" } else { "✦" }
        $st.FontSize = if ($si -eq 0) { 14 } else { 10 }
        $st.Foreground = New-PetBrush "#E9C86B"; $st.Opacity = 0; $st.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($st, 68 + $si * 24)
        [System.Windows.Controls.Canvas]::SetTop($st, 126 - ($si % 2) * 14)
        $str = New-Object System.Windows.Media.TranslateTransform; $st.RenderTransform = $str
        [void]$script:Fx.Children.Add($st)
        $sya = New-Object System.Windows.Media.Animation.DoubleAnimation(0, -18, [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(2000)))
        $sya.BeginTime = [TimeSpan]::FromMilliseconds(150 + $si * 180)
        $str.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $sya)
        $soa = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
        $soa.Duration = $sya.Duration; $soa.BeginTime = $sya.BeginTime
        [void]$soa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(0))))
        [void]$soa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.92, [TimeSpan]::FromMilliseconds(350))))
        [void]$soa.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame(0.0, [TimeSpan]::FromMilliseconds(2000))))
        $st.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $soa)
      }
      $script:FxTimer.Stop(); $script:FxTimer.Interval = [TimeSpan]::FromSeconds(2.8); $script:FxTimer.Start()
    }
    Show-Bubble ($script:NightLines[(Get-Random -Maximum $script:NightLines.Count)]) 4.0
  } catch {
    Set-AnimState 'idle'
  }
}
