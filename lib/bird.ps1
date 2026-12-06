# lib/bird.ps1 · 遛鸟：提笼遛弯 + 文曲星（知乎答案 -> 旋律）+ 几种小声音
#
# 依赖：$root（kanban-pet.ps1 里定义）、lib/ui.ps1 的 Show-Bubble / Start-Walk / Stop-Walk、
#       lib/bridge.ps1 的 $script:BridgeStorePath（网页鸟的持有情况）
# 设计：不联网。知乎答案来自 assets-bird/zhihu-answers.json（示例答案，可替换）。

$script:BirdAssetDir = Join-Path $root 'assets-bird'

$script:Bird = [pscustomobject]@{
  On          = $false
  StartedWalk = $false
  Phase       = [double]0.0
  FrameIndex  = 0
  FrameTick   = 0
  Answer      = $null
  MelodyPlayer = $null
  StepPlayer   = $null
  Frames      = @()
}

# ---------------------------------------------------------------- 声音合成
$script:BirdRate = 22050

function New-BirdBuffer([double]$seconds) {
  New-Object 'double[]' ([int]($seconds * $script:BirdRate))
}

function Add-BirdTone {
  param($Buf, [double]$Start, [double]$Freq, [double]$Dur, [double]$Amp = 0.16, [string]$Wave = 'sine')
  $rate = $script:BirdRate
  $i0 = [int]($Start * $rate)
  $n = [int]($Dur * $rate)
  for ($i = 0; $i -lt $n; $i++) {
    $idx = $i0 + $i
    if ($idx -lt 0 -or $idx -ge $Buf.Length) { continue }
    $t = $i / [double]$rate
    $env = [Math]::Sin([Math]::PI * $i / $n)          # 简单的起落包络
    $v = 0.0
    switch ($Wave) {
      'triangle' { $v = 2.0 / [Math]::PI * [Math]::Asin([Math]::Sin(2 * [Math]::PI * $Freq * $t)) }
      'soft'     { $v = [Math]::Sin(2 * [Math]::PI * $Freq * $t) * 0.8 + [Math]::Sin(2 * [Math]::PI * $Freq * 2 * $t) * 0.2 }
      default    { $v = [Math]::Sin(2 * [Math]::PI * $Freq * $t) }
    }
    $Buf[$idx] += $v * $env * $Amp
  }
}

function Add-BirdChirp {
  param($Buf, [double]$Start, [double]$Amp = 0.24)
  $rate = $script:BirdRate
  $dur = 0.11
  $i0 = [int]($Start * $rate)
  $n = [int]($dur * $rate)
  for ($i = 0; $i -lt $n; $i++) {
    $idx = $i0 + $i
    if ($idx -lt 0 -or $idx -ge $Buf.Length) { continue }
    $t = $i / [double]$rate
    $k = $i / [double]$n
    $f = 2100 + 1500 * $k + 260 * [Math]::Sin(2 * [Math]::PI * 55 * $t)
    $env = [Math]::Sin([Math]::PI * $k)
    $Buf[$idx] += [Math]::Sin(2 * [Math]::PI * $f * $t) * $env * $Amp
  }
}

function Add-BirdThump {
  param($Buf, [double]$Start, [double]$Amp = 0.10)
  $rate = $script:BirdRate
  $dur = 0.09
  $i0 = [int]($Start * $rate)
  $n = [int]($dur * $rate)
  for ($i = 0; $i -lt $n; $i++) {
    $idx = $i0 + $i
    if ($idx -lt 0 -or $idx -ge $Buf.Length) { continue }
    $t = $i / [double]$rate
    $env = [Math]::Exp(-24.0 * $t)
    $Buf[$idx] += [Math]::Sin(2 * [Math]::PI * 78 * $t) * $env * $Amp
  }
}

function New-BirdWavBytes {
  param([double[]]$Samples)
  $ms = New-Object System.IO.MemoryStream
  $bw = New-Object System.IO.BinaryWriter($ms)
  $dataLen = $Samples.Length * 2
  $ascii = [System.Text.Encoding]::ASCII
  $bw.Write($ascii.GetBytes('RIFF'))
  $bw.Write([int](36 + $dataLen))
  $bw.Write($ascii.GetBytes('WAVE'))
  $bw.Write($ascii.GetBytes('fmt '))
  $bw.Write([int]16)
  $bw.Write([int16]1)
  $bw.Write([int16]1)
  $bw.Write([int]$script:BirdRate)
  $bw.Write([int]($script:BirdRate * 2))
  $bw.Write([int16]2)
  $bw.Write([int16]16)
  $bw.Write($ascii.GetBytes('data'))
  $bw.Write([int]$dataLen)
  foreach ($s in $Samples) {
    $v = [Math]::Max(-1.0, [Math]::Min(1.0, $s))
    $bw.Write([int16][Math]::Round($v * 30000))
  }
  $bw.Flush()
  $bytes = $ms.ToArray()
  $bw.Dispose()
  $ms.Dispose()
  return , $bytes
}

function Play-BirdBytes {
  param([byte[]]$Bytes, [string]$Name, [switch]$Loop)
  if (-not $Bytes -or $Bytes.Length -lt 64) { return $null }
  $path = Join-Path $env:TEMP ('shilv-bird-' + $Name + '.wav')
  [System.IO.File]::WriteAllBytes($path, $Bytes)
  $p = New-Object System.Media.SoundPlayer($path)
  if ($Loop) { $p.PlayLooping() } else { $p.Play() }
  return $p
}

function Play-BirdHello {
  try {
    $b = New-BirdBuffer 1.5
    Add-BirdTone $b 0.00 523.25 0.34 0.14 'soft'
    Add-BirdTone $b 0.20 659.25 0.42 0.12 'soft'
    Add-BirdChirp $b 0.62 0.20
    Add-BirdChirp $b 0.80 0.16
    [void](Play-BirdBytes (New-BirdWavBytes $b) 'hello')
  } catch { Write-BridgeLog ("hello sound failed: " + $_.Exception.Message) }
}

function Play-BirdChirp {
  try {
    $b = New-BirdBuffer 0.45
    Add-BirdChirp $b 0.02 0.24
    Add-BirdChirp $b 0.16 0.20
    [void](Play-BirdBytes (New-BirdWavBytes $b) 'chirp')
  } catch { }
}

function Play-BirdSparkle {
  try {
    $b = New-BirdBuffer 0.8
    $notes = @(880.0, 1174.7, 1567.98)
    $k = 0
    foreach ($n in $notes) { Add-BirdTone $b (0.06 * $k) $n 0.18 0.10 'sine'; $k++ }
    [void](Play-BirdBytes (New-BirdWavBytes $b) 'sparkle')
  } catch { }
}

function Play-BirdFail {
  try {
    $b = New-BirdBuffer 0.7
    Add-BirdTone $b 0.00 220.0 0.18 0.10 'triangle'
    Add-BirdTone $b 0.22 174.6 0.28 0.10 'triangle'
    [void](Play-BirdBytes (New-BirdWavBytes $b) 'fail')
  } catch { }
}

function Start-BirdSteps {
  try {
    $b = New-BirdBuffer 2.4
    for ($i = 0; $i -lt 4; $i++) { Add-BirdThump $b (0.0 + 0.6 * $i) 0.075 }
    Add-BirdTone $b 0.30 392.0 0.05 0.05 'sine'
    Add-BirdTone $b 1.50 440.0 0.05 0.045 'sine'
    $script:Bird.StepPlayer = Play-BirdBytes (New-BirdWavBytes $b) 'steps' -Loop
  } catch { }
}

function Stop-BirdSteps {
  try {
    if ($script:Bird.StepPlayer) { $script:Bird.StepPlayer.Stop(); $script:Bird.StepPlayer.Dispose() }
  } catch { }
  $script:Bird.StepPlayer = $null
}

# ---------------------------------------------------------------- 文曲星
$script:BirdScale = @(0, 2, 4, 7, 9)   # 五声音阶（宫商角徵羽）

function Get-BirdAnswerBank {
  $path = Join-Path $script:BirdAssetDir 'zhihu-answers.json'
  if (-not (Test-Path -LiteralPath $path)) { return @() }
  try {
    $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $obj = $raw | ConvertFrom-Json
    if ($obj -and $obj.answers) { return @($obj.answers) }
  } catch { }
  return @()
}

function Play-BirdMelody {
  param([string]$Text)
  $chars = @()
  foreach ($ch in $Text.ToCharArray()) {
    $code = [int]$ch
    if ($code -lt 0x4E00) { continue }     # 只要汉字
    $chars += $code
    if ($chars.Count -ge 18) { break }
  }
  if ($chars.Count -lt 3) { $chars = @(0x82B1, 0x5F00, 0x4E86, 0x4F60, 0x597D) }
  $step = 0.19
  $total = $chars.Count * $step + 1.2
  $b = New-BirdBuffer $total
  $i = 0
  foreach ($code in $chars) {
    $deg = $script:BirdScale[$code % 5]
    $oct = [int](($code / 5) % 3) - 1
    $freq = 293.66 * [Math]::Pow(2.0, $oct) * [Math]::Pow(2.0, $deg / 12.0)
    Add-BirdTone $b ($i * $step) $freq 0.17 0.11 'soft'
    if (($i % 6) -eq 5) { Add-BirdChirp $b ($i * $step + 0.05) 0.22 }
    $i++
  }
  Add-BirdTone $b ($i * $step + 0.05) 587.33 0.4 0.09 'soft'
  if ($script:Bird.MelodyPlayer) { try { $script:Bird.MelodyPlayer.Stop(); $script:Bird.MelodyPlayer.Dispose() } catch { } }
  $script:Bird.MelodyPlayer = Play-BirdBytes (New-BirdWavBytes $b) 'melody'
}

# ---------------------------------------------------------------- 网页鸟
function Get-WebBirdList {
  try {
    if (-not $script:BridgeStorePath -or -not (Test-Path -LiteralPath $script:BridgeStorePath)) { return @() }
    $raw = Get-Content -LiteralPath $script:BridgeStorePath -Raw -Encoding UTF8 -ErrorAction Stop
    $store = $raw | ConvertFrom-Json
    $v = $null
    if ($store -and $store.keys) { $v = $store.keys.yhw_birds }
    if (-not $v) { return @() }
    $arr = $v | ConvertFrom-Json
    return @($arr)
  } catch { return @() }
}

# ---------------------------------------------------------------- 遛鸟
function Update-BirdSwing {
  if (-not $script:Bird.On) { return }
  $script:Bird.Phase += 0.21
  $angle = [Math]::Sin($script:Bird.Phase) * 11.0
  if ($script:BirdSwing) { $script:BirdSwing.Angle = $angle }
  # 跟着步子轻微上下颠
  if ($script:BirdCage) {
    $bob = [Math]::Sin($script:Bird.Phase * 2.0) * 1.6
    [System.Windows.Controls.Canvas]::SetTop($script:BirdCage, 245.0 + $bob)
  }
  # 往左走时人物会镜像，笼子跟着镜像，始终在提它的那只手边
  if ($script:BirdMirror) {
    $s = 1.0
    if ($script:Walk -and $script:Walk.Enabled -and [int]$script:Walk.Dir -lt 0) { $s = -1.0 }
    if ([double]$script:BirdMirror.ScaleX -ne $s) { $script:BirdMirror.ScaleX = $s }
  }
  $script:Bird.FrameTick++
  if ($script:Bird.FrameTick -ge 14) {
    $script:Bird.FrameTick = 0
    if ($script:BirdFrames.Count -gt 0) {
      $script:Bird.FrameIndex = ($script:Bird.FrameIndex + 1) % $script:BirdFrames.Count
      if ($script:BirdCage) { $script:BirdCage.Source = $script:BirdFrames[$script:Bird.FrameIndex] }
    }
  }
}

function Load-BirdFrames {
  $script:BirdFrames = @()
  foreach ($n in @('cage-1.png', 'cage-2.png')) {
    $p = Join-Path $script:BirdAssetDir $n
    if (Test-Path -LiteralPath $p) {
      try {
        $uri = New-Object System.Uri($p)
        $img = New-Object System.Windows.Media.Imaging.BitmapImage($uri)
        $img.CacheOption = 'OnLoad'
        $script:BirdFrames += $img
      } catch { }
    }
  }
}

function Start-BirdWalk {
  if ($script:Bird.On) { return }
  Load-BirdFrames
  if ($script:BirdFrames.Count -eq 0) {
    Show-Bubble '笼子还没画好，先不遛了。' 3
    return
  }
  $ans = $null
  $bank = @(Get-BirdAnswerBank)
  if ($bank.Count -gt 0) { $ans = Get-Random -InputObject $bank }
  $script:Bird.Answer = $ans
  $script:Bird.On = $true
  $script:Bird.FrameIndex = 0
  $script:Bird.FrameTick = 0
  $script:Bird.Phase = 0
  if ($script:BirdLayer) { $script:BirdLayer.Visibility = 'Visible' }
  if ($script:BirdCage) { $script:BirdCage.Source = $script:BirdFrames[0] }
  $script:Bird.StartedWalk = $false
  if (-not $script:Walk.Enabled) {
    Start-Walk
    $script:Bird.StartedWalk = $true
  }
  $script:BirdSwingTimer.Start()
  Start-BirdSteps
  $line = '提着小笼，出门遛弯。'
  $birds = @(Get-WebBirdList)
  if ($birds.Count -gt 0 -and $birds[0].name) {
    $line = ('带着{0}出门遛弯。' -f $birds[0].name)
  }
  if ($ans) {
    $line = $line + ('文曲星挑了「{0}」，哼给你听。' -f $ans.q)
    Play-BirdMelody $ans.text
  }
  Show-Bubble $line 6
  Write-BridgeLog ('bird walk: ' + $line)
}

function Stop-BirdWalk {
  if (-not $script:Bird.On) { return }
  $script:Bird.On = $false
  if ($script:BirdLayer) { $script:BirdLayer.Visibility = 'Collapsed' }
  if ($script:BirdSwingTimer) { $script:BirdSwingTimer.Stop() }
  Stop-BirdSteps
  if ($script:Bird.MelodyPlayer) {
    try { $script:Bird.MelodyPlayer.Stop(); $script:Bird.MelodyPlayer.Dispose() } catch { }
    $script:Bird.MelodyPlayer = $null
  }
  if ($script:Bird.StartedWalk -and $script:Walk.Enabled) { Stop-Walk }
  $script:Bird.StartedWalk = $false
}

function Toggle-BirdWalk {
  if ($script:Bird.On) {
    Stop-BirdWalk
    Show-Bubble '回家了，笼子挂回窗边。' 3
  } else {
    Start-BirdWalk
  }
}

function Initialize-Bird {
  Load-BirdFrames
  $script:BirdSwingTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:BirdSwingTimer.Interval = [TimeSpan]::FromMilliseconds(45)
  $script:BirdSwingTimer.Add_Tick({ Update-BirdSwing })
  if ($script:BirdLayer) {
    $script:BirdMirror = New-Object System.Windows.Media.ScaleTransform(1.0, 1.0)
    $script:BirdLayer.RenderTransform = $script:BirdMirror
    $script:BirdLayer.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
  }
}
