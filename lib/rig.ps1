# route2 rig: body / upper arm / forearm+hand / can, two-bone IK watering with real-world physics.
# Reads/writes the $script:Rig* variables bound by the main script via FindName:
# RigHost, RigBody, RigUpper, RigUpperRot, RigUpperTrans, RigFore, RigForeRot,
# RigForeTrans, RigCan, RigCanRot, RigCanTrans, RigStream, RigSplash, WaterTimer.
# Also uses Set-AnimState / New-PetBrush / Kanban / HostRotate / HostScale from the main script.

function Get-SmoothStep([double]$t) {
  $u = [Math]::Max(0.0, [Math]::Min(1.0, $t))
  return $u * $u * (3.0 - 2.0 * $u)
}

function Get-EaseOutCubic([double]$t) {
  $u = [Math]::Max(0.0, [Math]::Min(1.0, $t))
  $v = 1.0 - $u
  return 1.0 - $v * $v * $v
}

function Get-EaseInOutCubic([double]$t) {
  $u = [Math]::Max(0.0, [Math]::Min(1.0, $t))
  if ($u -lt 0.5) { return 4.0 * $u * $u * $u }
  $v = -2.0 * $u + 2.0
  return 1.0 - ($v * $v * $v) / 2.0
}

function RigUpdate([double]$tx, [double]$ty, [double]$wristExtraDeg = 0.0) {
  $S = @(98.0, 155.0); $E0 = @(96.0, 189.5); $W0 = @(95.0, 204.0)
  $L1 = 34.56; $L2 = 14.5
  $restUpper = [Math]::Atan2($E0[1] - $S[1], $E0[0] - $S[0])
  $restFore = [Math]::Atan2($W0[1] - $E0[1], $W0[0] - $E0[0])
  $dx = $tx - $S[0]; $dy = $ty - $S[1]
  $d = [Math]::Sqrt($dx * $dx + $dy * $dy)
  $d = [Math]::Min([Math]::Max($d, 6.0), $L1 + $L2 - 0.5)
  $cosA = ($L1 * $L1 + $d * $d - $L2 * $L2) / (2.0 * $L1 * $d)
  $cosA = [Math]::Max(-1.0, [Math]::Min(1.0, $cosA))
  $a = [Math]::Acos($cosA)
  $baseAng = [Math]::Atan2($dy, $dx)
  $ex = $S[0] + $L1 * [Math]::Cos($baseAng - $a)
  $ey = $S[1] + $L1 * [Math]::Sin($baseAng - $a)
  $wx = $S[0] + $d * [Math]::Cos($baseAng)
  $wy = $S[1] + $d * [Math]::Sin($baseAng)
  $upperAng = [Math]::Atan2($ey - $S[1], $ex - $S[0])
  $foreAng = [Math]::Atan2($wy - $ey, $wx - $ex)

  $script:RigUpperRot.Angle = ($upperAng - $restUpper) * 180.0 / [Math]::PI
  $script:RigForeTrans.X = $ex - $E0[0]
  $script:RigForeTrans.Y = $ey - $E0[1]
  $canRotDeg = $wristExtraDeg
  $script:RigForeRot.Angle = 0.35 * (($foreAng - $restFore) * 180.0 / [Math]::PI) + 0.65 * $canRotDeg
  $script:RigCanTrans.X = $wx - $W0[0]
  $script:RigCanTrans.Y = $wy - $W0[1]
  $script:RigCanRot.Angle = $canRotDeg

  $ang = $canRotDeg * [Math]::PI / 180.0
  $dxs = 58.0 - $W0[0]; $dys = 231.0 - $W0[1]
  $sx = $wx + $dxs * [Math]::Cos($ang) - $dys * [Math]::Sin($ang)
  $sy = $wy + $dxs * [Math]::Sin($ang) + $dys * [Math]::Cos($ang)
  $script:RigSpout = @($sx, $sy)
}

$script:RigWaterT0 = [DateTime]::Now
$script:RigWaterLastTick = [DateTime]::Now
$script:RigDropAcc = 0.0
$script:RigRippleAcc = 0.0
$script:RigDrops = New-Object System.Collections.ArrayList
$script:RigSplashes = New-Object System.Collections.ArrayList
$script:RigRipples = New-Object System.Collections.ArrayList
$script:RigWaterRand = New-Object System.Random

$script:RigWaterTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:RigWaterTimer.Interval = [TimeSpan]::FromMilliseconds(20)
$script:RigWaterTimer.Add_Tick({
  if ($script:AnimState -ne 'watering') { return }
  $now = [DateTime]::Now
  $elapsed = ($now - $script:RigWaterT0).TotalSeconds
  $dt = ($now - $script:RigWaterLastTick).TotalSeconds
  $script:RigWaterLastTick = $now
  if ($dt -le 0.0 -or $dt -gt 0.1) { $dt = 0.02 }

  # 1. 四阶段 IK + 重心前倾 + 手腕倾倒角
  # 0.00-0.30s: 起手前伸 + 倾壶
  # 0.30-1.55s: 稳定浇注（随呼吸与水流反作用力微晃）
  # 1.55-1.98s: 收壶回位
  $restX = 95.0; $restY = 204.0
  $pourX = 74.0; $pourY = 196.0
  $targetExtra = -26.0
  $targetLean = -2.2

  if ($elapsed -lt 0.30) {
    $k = Get-EaseInOutCubic ($elapsed / 0.30)
    $tx = $restX + ($pourX - $restX) * $k
    $ty = $restY + ($pourY - $restY) * $k
    $wristDeg = $targetExtra * (Get-EaseOutCubic ([Math]::Max(0.0, ($elapsed - 0.05) / 0.25)))
    $lean = $targetLean * $k
  } elseif ($elapsed -lt 1.55) {
    $swayT = $elapsed - 0.30
    $tx = $pourX + [Math]::Sin($swayT * 4.2) * 1.6
    $ty = $pourY + [Math]::Cos($swayT * 3.1) * 1.4
    $wristDeg = $targetExtra + [Math]::Sin($swayT * 5.0) * 2.2
    $lean = $targetLean + [Math]::Sin($swayT * 2.8) * 0.35
  } else {
    $k = Get-EaseInOutCubic (($elapsed - 1.55) / 0.42)
    $tx = $pourX + ($restX - $pourX) * $k
    $ty = $pourY + ($restY - $pourY) * $k
    $kWrist = Get-EaseOutCubic (($elapsed - 1.50) / 0.32)
    $wristDeg = $targetExtra * (1.0 - $kWrist)
    $lean = $targetLean * (1.0 - $k)
  }

  RigUpdate $tx $ty $wristDeg
  if ($script:HostRotate) { $script:HostRotate.Angle = $lean }
  if ($script:HostScale) {
    $breathe = [Math]::Sin($elapsed * 3.2) * 0.006
    $script:HostScale.ScaleY = 1.0 + $breathe
    $script:HostScale.ScaleX = 1.0 - $breathe * 0.5
  }

  $sp = $script:RigSpout
  if (-not $sp) { return }

  # 花盆土面落点（RigHost 300x300 坐标系，已补偿轻微前倾）
  # 花盆 PotHost 左 76 + 盆土中心 24 = 设计 100；RigHost 原点在设计 (40,98)、缩放 0.8
  $landX = 85.0
  $landY = 274.0

  # 重力抛物线物理参数：x(t)=x0+vx*t, y(t)=y0+vy*t+0.5*g*t^2
  $g = 920.0
  $flightT = 0.35
  $vx0 = ($landX - $sp[0]) / $flightT
  $vy0 = ($landY - $sp[1] - 0.5 * $g * $flightT * $flightT) / $flightT

  # 2. 水柱子段：0.22-0.38s 头部从壶嘴伸向花盆；1.52-1.74s 尾部从壶嘴断开落尽
  $u0 = 0.0
  $u1 = 0.0
  if ($elapsed -ge 0.22 -and $elapsed -lt 1.52) {
    $u0 = 0.0
    $u1 = [Math]::Min(1.0, ($elapsed - 0.22) / 0.16)
  } elseif ($elapsed -ge 1.52 -and $elapsed -lt 1.74) {
    $u0 = [Math]::Min(1.0, ($elapsed - 1.52) / 0.20)
    $u1 = 1.0
  }

  if ($u1 -gt ($u0 + 0.02)) {
    # 对抛物线采样生成平滑分段（精确对应 [u0, u1] 时间段）
    $steps = 8
    $tStart = $u0 * $flightT
    $tEnd = $u1 * $flightT
    $fig = New-Object System.Windows.Media.PathFigure
    $px0 = $sp[0] + $vx0 * $tStart
    $py0 = $sp[1] + $vy0 * $tStart + 0.5 * $g * $tStart * $tStart
    $fig.StartPoint = New-Object System.Windows.Point($px0, $py0)
    $poly = New-Object System.Windows.Media.PolyLineSegment
    for ($s = 1; $s -le $steps; $s++) {
      $tt = $tStart + ($tEnd - $tStart) * ($s / [double]$steps)
      $px = $sp[0] + $vx0 * $tt
      $py = $sp[1] + $vy0 * $tt + 0.5 * $g * $tt * $tt
      [void]$poly.Points.Add((New-Object System.Windows.Point($px, $py)))
    }
    [void]$fig.Segments.Add($poly)
    $geo = New-Object System.Windows.Media.PathGeometry
    [void]$geo.Figures.Add($fig)
    $script:RigStream.Data = $geo
    $script:RigStream.Opacity = 0.72
    $script:RigStream.StrokeThickness = 3.2
  } else {
    $script:RigStream.Opacity = 0
    $script:RigStream.Data = $null
  }

  # 3. 粒子发射：沿物理抛物线加速下落的水滴
  $rnd = $script:RigWaterRand
  if ($elapsed -ge 0.22 -and $elapsed -le 1.52) {
    $script:RigDropAcc += $dt
    while ($script:RigDropAcc -ge 0.032) {
      $script:RigDropAcc -= 0.032
      $jvx = $vx0 + ($rnd.NextDouble() - 0.5) * 14.0
      $jvy = $vy0 + ($rnd.NextDouble() - 0.5) * 12.0
      [void]$script:RigDrops.Add(@{
        X = $sp[0] + ($rnd.NextDouble() - 0.5) * 2.5
        Y = $sp[1] + ($rnd.NextDouble() - 0.5) * 2.5
        Vx = $jvx
        Vy = $jvy
        Size = 2.4 + $rnd.NextDouble() * 1.8
        Light = ($rnd.Next(0, 3) -eq 0)
      })
    }
  }

  if ($elapsed -ge 0.36 -and $elapsed -le 1.68) {
    $script:RigRippleAcc += $dt
    if ($script:RigRippleAcc -ge 0.16) {
      $script:RigRippleAcc -= 0.16
      [void]$script:RigRipples.Add(@{
        X = $landX + ($rnd.NextDouble() - 0.5) * 6.0
        Y = $landY + ($rnd.NextDouble() - 0.5) * 2.0
        Age = 0.0
        MaxAge = 0.44
      })
    }
  }

  # 4. 物理步进更新：水滴 + 飞溅水花 + 波纹
  $nextDrops = New-Object System.Collections.ArrayList
  foreach ($d in $script:RigDrops) {
    $d.Vy += $g * $dt
    $d.X += $d.Vx * $dt
    $d.Y += $d.Vy * $dt
    if ($d.Y -ge $landY) {
      # 落入花盆：触发飞溅小水珠
      $spCount = 1 + $rnd.Next(0, 2)
      for ($k = 0; $k -lt $spCount; $k++) {
        [void]$script:RigSplashes.Add(@{
          X = $d.X + ($rnd.NextDouble() - 0.5) * 5.0
          Y = $landY
          Vx = ($rnd.NextDouble() - 0.5) * 76.0
          Vy = -32.0 - $rnd.NextDouble() * 52.0
          Size = 1.6 + $rnd.NextDouble() * 1.8
          Age = 0.0
          MaxAge = 0.34 + $rnd.NextDouble() * 0.14
        })
      }
    } else {
      [void]$nextDrops.Add($d)
    }
  }
  $script:RigDrops = $nextDrops

  $nextSplashes = New-Object System.Collections.ArrayList
  foreach ($s in $script:RigSplashes) {
    $s.Age += $dt
    if ($s.Age -lt $s.MaxAge) {
      $s.Vx *= 0.98
      $s.Vy += 380.0 * $dt
      $s.X += $s.Vx * $dt
      $s.Y += $s.Vy * $dt
      if ($s.Y -le ($landY + 3.0)) {
        [void]$nextSplashes.Add($s)
      }
    }
  }
  $script:RigSplashes = $nextSplashes

  $nextRipples = New-Object System.Collections.ArrayList
  foreach ($r in $script:RigRipples) {
    $r.Age += $dt
    if ($r.Age -lt $r.MaxAge) {
      [void]$nextRipples.Add($r)
    }
  }
  $script:RigRipples = $nextRipples

  # 5. 渲染到 RigSplash Canvas
  $canvas = $script:RigSplash
  $canvas.Children.Clear()

  # 落点柔和水光
  if ($elapsed -ge 0.34 -and $elapsed -le 1.72) {
    $glowOp = 0.45
    if ($elapsed -lt 0.46) { $glowOp = 0.45 * (($elapsed - 0.34) / 0.12) }
    elseif ($elapsed -gt 1.56) { $glowOp = 0.45 * (1.0 - ($elapsed - 1.56) / 0.16) }
    $gl = New-Object System.Windows.Shapes.Ellipse
    $gl.Width = 22; $gl.Height = 8
    $gl.Fill = New-PetBrush "#D9F4FF"
    $gl.Opacity = [Math]::Max(0.0, $glowOp)
    [System.Windows.Controls.Canvas]::SetLeft($gl, $landX - 11)
    [System.Windows.Controls.Canvas]::SetTop($gl, $landY - 4)
    [void]$canvas.Children.Add($gl)
  }

  # 扩散波纹
  foreach ($r in $script:RigRipples) {
    $p = $r.Age / $r.MaxAge
    $ep = Get-EaseOutCubic $p
    $rw = 7.0 + 24.0 * $ep
    $rh = 3.0 + 7.5 * $ep
    $el = New-Object System.Windows.Shapes.Ellipse
    $el.Width = $rw; $el.Height = $rh
    $el.Stroke = New-PetBrush "#C8ECF8"
    $el.StrokeThickness = 1.4 * (1.0 - 0.5 * $p)
    $el.Opacity = 0.85 * (1.0 - $p)
    [System.Windows.Controls.Canvas]::SetLeft($el, $r.X - $rw / 2.0)
    [System.Windows.Controls.Canvas]::SetTop($el, $r.Y - $rh / 2.0)
    [void]$canvas.Children.Add($el)
  }

  # 下落水滴（沿速度方向拉长并旋转）
  foreach ($d in $script:RigDrops) {
    $spd = [Math]::Sqrt($d.Vx * $d.Vx + $d.Vy * $d.Vy)
    $stretch = [Math]::Min(2.4, 1.0 + $spd / 220.0)
    $el = New-Object System.Windows.Shapes.Ellipse
    $el.Width = $d.Size * $stretch
    $el.Height = $d.Size * 0.85
    $el.Fill = if ($d.Light) { New-PetBrush "#F2FCFF" } else { New-PetBrush "#9EE0F7" }
    $el.Opacity = 0.92
    $angDeg = [Math]::Atan2($d.Vy, $d.Vx) * 180.0 / [Math]::PI
    $rt = New-Object System.Windows.Media.RotateTransform($angDeg)
    $rt.CenterX = $el.Width / 2.0; $rt.CenterY = $el.Height / 2.0
    $el.RenderTransform = $rt
    [System.Windows.Controls.Canvas]::SetLeft($el, $d.X - $el.Width / 2.0)
    [System.Windows.Controls.Canvas]::SetTop($el, $d.Y - $el.Height / 2.0)
    [void]$canvas.Children.Add($el)
  }

  # 飞溅水珠
  foreach ($s in $script:RigSplashes) {
    $p = $s.Age / $s.MaxAge
    $el = New-Object System.Windows.Shapes.Ellipse
    $el.Width = $s.Size; $el.Height = $s.Size
    $el.Fill = New-PetBrush "#DFF6FF"
    $el.Opacity = 0.9 * (1.0 - $p * $p)
    [System.Windows.Controls.Canvas]::SetLeft($el, $s.X - $s.Size / 2.0)
    [System.Windows.Controls.Canvas]::SetTop($el, $s.Y - $s.Size / 2.0)
    [void]$canvas.Children.Add($el)
  }
})

function Start-RigWater {
  if ($script:AnimState -eq 'watering') { return $true }
  Set-AnimState 'watering'
  $script:RigHost.Visibility = [System.Windows.Visibility]::Visible
  $script:Kanban.Visibility = [System.Windows.Visibility]::Collapsed
  if ($script:RigCan) { $script:RigCan.Visibility = [System.Windows.Visibility]::Visible; $script:RigCan.Opacity = 1 }
  $script:RigDrops.Clear()
  $script:RigSplashes.Clear()
  $script:RigRipples.Clear()
  $script:RigDropAcc = 0.0
  $script:RigRippleAcc = 0.0
  $script:RigWaterT0 = [DateTime]::Now
  $script:RigWaterLastTick = $script:RigWaterT0
  RigUpdate 95.0 204.0 0.0
  $script:RigWaterTimer.Start()
  if ($script:SfxPlayer -and $script:WaterSfxWav) { try { $script:SfxPlayer.Open([Uri]$script:WaterSfxWav); $script:SfxPlayer.Volume = $script:MasterVolume; $script:SfxPlayer.Play() } catch { } }
  $script:WaterTimer.Stop()
  $script:WaterTimer.Interval = [TimeSpan]::FromMilliseconds(2020)
  $script:WaterTimer.Start()
  return $true
}

function Stop-RigWater {
  if ($script:RigWaterTimer) { $script:RigWaterTimer.Stop() }
  if ($script:RigStream) { $script:RigStream.Opacity = 0; $script:RigStream.Data = $null }
  if ($script:RigSplash) { $script:RigSplash.Children.Clear() }
  $script:RigDrops.Clear()
  $script:RigSplashes.Clear()
  $script:RigRipples.Clear()
  if ($script:HostRotate) { $script:HostRotate.Angle = 0 }
  if ($script:HostScale) { $script:HostScale.ScaleX = 1.0; $script:HostScale.ScaleY = 1.0 }
  if ($script:RigHost) { $script:RigHost.Visibility = [System.Windows.Visibility]::Collapsed }
  if ($script:Kanban) { $script:Kanban.Visibility = [System.Windows.Visibility]::Visible }
}
