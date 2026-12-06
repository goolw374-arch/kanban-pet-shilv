# 拾律桥 · 桌宠侧：本地服务管理 + 与网页版的数据同步（UTF-8 BOM 必须保留）

$script:BridgePort = 0
$script:BridgeProc = $null
$script:BridgeDown = $false
$script:BridgeSyncTimer = $null
$script:BridgeBusy = $false
$script:BridgeLastStamp = ''
$script:WebNotes = $null
$script:BindPick = $null
$script:NoBridge = $false
$script:BridgeStateDir = Join-Path $env:APPDATA 'ShilvKanban'
$script:BridgeStorePath = Join-Path $script:BridgeStateDir 'shilv-store.json'
$script:BridgeConfigPath = Join-Path $script:BridgeStateDir 'bridge.json'
$script:BridgeLogPath = Join-Path $script:BridgeStateDir 'bridge.log'
$script:WebStoryByFlower = @{ '海棠' = 'haitang'; '菊' = 'ju'; '莲' = 'lian'; '兰' = 'lan' }

function Write-BridgeLog([string]$msg) {
  try {
    if (-not (Test-Path -LiteralPath $script:BridgeStateDir)) { New-Item -ItemType Directory -Force -Path $script:BridgeStateDir | Out-Null }
    Add-Content -LiteralPath $script:BridgeLogPath -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg) -Encoding UTF8
  } catch { }
}

function Get-BridgeConfig {
  $cfg = @{ port = 17890; html = ''; autoStart = $true }
  if (Test-Path -LiteralPath $script:BridgeConfigPath) {
    try {
      $d = [IO.File]::ReadAllText($script:BridgeConfigPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
      foreach ($p in $d.PSObject.Properties) { $cfg[$p.Name] = $p.Value }
    } catch { }
  }
  if (-not $cfg.html) {
    $cand = Join-Path $root '拾律-v7.8-园林.html'
    if (-not (Test-Path -LiteralPath $cand)) {
      $cand = Join-Path $root '拾律-v7.8-园林(2).html'
    }
    if (-not (Test-Path -LiteralPath $cand)) {
      $cand = $env:SHILV_HTML
    }
    $cfg.html = $cand
  }
  return $cfg
}

function Test-BridgeHealth([int]$port) {
  if ($port -le 0) { return $false }
  try {
    $wc = New-Object System.Net.WebClient
    $wc.Proxy = $null
    $wc.Encoding = [Text.Encoding]::UTF8
    $s = $wc.DownloadString("http://127.0.0.1:$port/api/health")
    return ($s -match '"ok"\s*:\s*true')
  } catch { return $false }
}

function Get-BridgeYardUrl {
  if ($script:BridgePort -le 0) { return $null }
  return "http://127.0.0.1:$($script:BridgePort)/yard"
}

function Start-Bridge {
  if ($script:NoBridge) { $script:BridgeDown = $true; Write-BridgeLog 'bridge disabled by -NoBridge'; return }
  $cfg = Get-BridgeConfig
  if (-not $cfg.autoStart) { $script:BridgeDown = $true; Write-BridgeLog 'autoStart=false，跳过'; return }
  $port = [int]$cfg.port
  if (Test-BridgeHealth $port) {
    # 只复用「自己的子进程」；上一个桌宠残留的服务会自杀，不能当真
    $mine = $false
    $hpid = 0
    try {
      $h = (New-Object System.Net.WebClient).DownloadString("http://127.0.0.1:$port/api/health") | ConvertFrom-Json
      $hpid = [int]$h.pid
    } catch { }
    if ($hpid -gt 0) {
      try {
        $wp = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $hpid) -ErrorAction Stop
        $mine = ([int]$wp.ParentProcessId -eq $PID)
      } catch { }
    }
    if ($mine) {
      $script:BridgePort = $port
      $script:BridgeDown = $false
      Write-BridgeLog "复用已在运行的服务 端口 $port"
      Sync-FlowersFromBridge
      Start-BridgeTimer
      return
    }
    if ($hpid -gt 0) {
      Write-BridgeLog ("端口 " + $port + " 上的服务 pid=" + $hpid + " 不是本进程的子进程，重启它")
      try { Stop-Process -Id $hpid -Force -ErrorAction SilentlyContinue } catch { }
      Start-Sleep -Milliseconds 500
    }
  }
  $server = Join-Path $root 'bridge-server.ps1'
  if (-not (Test-Path -LiteralPath $server)) { $script:BridgeDown = $true; Write-BridgeLog '缺少 bridge-server.ps1'; return }
  try {
    $argStr = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$server`" -Port $port -ParentPid $PID -HtmlPath `"$($cfg.html)`""
    $script:BridgeProc = Start-Process -FilePath 'powershell.exe' -ArgumentList $argStr -WindowStyle Hidden -PassThru
  } catch {
    $script:BridgeDown = $true
    Write-BridgeLog ("启动服务失败: " + $_.Exception.Message)
    return
  }
  $ok = $false
  for ($i = 0; $i -lt 60 -and -not $ok; $i++) {
    Start-Sleep -Milliseconds 150
    $ok = Test-BridgeHealth $port
  }
  if (-not $ok) {
    $cfg2 = Get-BridgeConfig
    $p2 = [int]$cfg2.port
    if ($p2 -ne $port -and (Test-BridgeHealth $p2)) { $port = $p2; $ok = $true }
  }
  if ($ok) {
    $script:BridgePort = $port
    $script:BridgeDown = $false
    Write-BridgeLog "服务已就绪 端口 $port"
    Sync-FlowersFromBridge
    Start-BridgeTimer
  } else {
    $script:BridgeDown = $true
    Write-BridgeLog '服务启动后 9 秒内没有响应'
  }
}

function Stop-Bridge {
  if ($script:BridgeSyncTimer) { try { $script:BridgeSyncTimer.Stop() } catch { }; $script:BridgeSyncTimer = $null }
  if ($script:BridgeProc) {
    try { Stop-Process -Id $script:BridgeProc.Id -Force -ErrorAction SilentlyContinue } catch { }
    $script:BridgeProc = $null
  }
  $script:BridgePort = 0
}

function Start-BridgeTimer {
  if ($script:BridgeSyncTimer) { return }
  $script:BridgeSyncTimer = New-Object System.Windows.Threading.DispatcherTimer
  $script:BridgeSyncTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
  $script:BridgeSyncTimer.Add_Tick({
    if ($script:BridgeBusy) { return }
    $script:BridgeBusy = $true
    try {
      $script:BridgeTicks = [int]$script:BridgeTicks + 1
      if ($script:BridgeTicks -le 3) { Write-BridgeLog ("timer tick " + $script:BridgeTicks + " port=" + $script:BridgePort + " down=" + $script:BridgeDown) }
      Sync-FlowersFromBridge
      if ($script:BridgePort -le 0) { return }
      if (-not (Test-BridgeHealth $script:BridgePort)) {
        if (-not $script:BridgeDown) { Write-BridgeLog '服务失联，暂停同步' }
        $script:BridgeDown = $true
        $nowMs = [Environment]::TickCount
        if (($nowMs - [int]$script:BridgeReviveAt) -gt 12000) {
          $script:BridgeReviveAt = $nowMs
          Write-BridgeLog '服务失联，尝试重启'
          try { Start-Bridge } catch { Write-BridgeLog ("重启服务失败: " + $_.Exception.Message) }
        }
      } else {
        $script:BridgeDown = $false
      }
    } catch { } finally { $script:BridgeBusy = $false }
  })
  $script:BridgeSyncTimer.Start()
}

function Resolve-WebBinding($f) {
  if ($f.webId) { return [string]$f.webId }
  $n = [string]$f.Name
  if ($script:WebStoryByFlower.ContainsKey($n)) { return ('garden-' + $script:WebStoryByFlower[$n]) }
  return $null
}

function Convert-WebTimeToIso($v) {
  if ($null -eq $v) { return '' }
  if ($v -is [string]) {
    if ($v -match '^\d+$') { $v = [long]$v } else { return $v }
  }
  try {
    $dt = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$v).ToLocalTime()
    return $dt.ToString('o')
  } catch { return '' }
}

function Sync-FlowersFromBridge {
  if ($script:BridgePort -le 0) { return }
  $path = $script:BridgeStorePath
  if (-not (Test-Path -LiteralPath $path)) { return }
  $stamp = ''
  try {
    $fi = Get-Item -LiteralPath $path
    $stamp = "$($fi.Length)-$($fi.LastWriteTimeUtc.Ticks)"
  } catch { return }
  if ($stamp -eq $script:BridgeLastStamp) { return }
  Write-BridgeLog ('sync: 读到新 store ' + $stamp)
  $st = $null
  try { $st = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return }
  if ($null -eq $st) { return }
  $script:BridgeLastStamp = $stamp
  $notes = $null
  if ($st.keys -and $st.keys.sl_econ_v1) {
    try {
      $e = [string]$st.keys.sl_econ_v1 | ConvertFrom-Json
      if ($null -ne $e.notes) { $notes = [int]$e.notes }
    } catch { }
  }
  $changed = $false
  if ($notes -ne $script:WebNotes) { $script:WebNotes = $notes; $changed = $true }
  $yard = @{}
  if ($st.keys -and $st.keys.yhw_yard) {
    try {
      $y = [string]$st.keys.yhw_yard | ConvertFrom-Json
      foreach ($p in $y.PSObject.Properties) { $yard[$p.Name] = $p.Value }
    } catch { }
  }
  foreach ($f in $script:Flowers) {
    $rid = Resolve-WebBinding $f
    if (-not $rid) { continue }
    if (-not $yard.ContainsKey($rid)) { continue }
    if (Apply-WebCare $f $yard[$rid]) { $changed = $true }
    if (-not $f.webId) { $f | Add-Member -NotePropertyName webId -NotePropertyValue $rid -Force }
  }
  if ($changed) {
    Save-Garden
    Write-BridgeLog '从网页拉取到新进度'
    try { if ($script:AnimState -eq 'idle') { Show-Flower } } catch { }
    try { if (Get-Command Play-BirdSparkle -ErrorAction SilentlyContinue) { Play-BirdSparkle } } catch { }
  }
}

function Push-PetCare($f) {
  if ($script:BridgePort -le 0 -or $script:BridgeDown) { return }
  $rid = Resolve-WebBinding $f
  if (-not $rid) { return }
  $c = Get-Care $f
  $body = @{
    rid  = $rid
    care = @{
      water = [int]$c.water; fert = [int]$c.fert; listen = [int]$c.listen
      wDay = [string]$c.wDay; wCount = [int]$c.wCount
      fDay = [string]$c.fDay; fCount = [int]$c.fCount
      lastWater = [string]$c.lastWater
    }
  } | ConvertTo-Json -Depth 5 -Compress
  try {
    $wc = New-Object System.Net.WebClient
    $wc.Proxy = $null
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['Content-Type'] = 'text/plain; charset=utf-8'
    [void]$wc.UploadString("http://127.0.0.1:$($script:BridgePort)/api/care", 'POST', $body)
    $script:BridgeLastStamp = ''
  } catch {
    Write-BridgeLog ("推送失败: " + $_.Exception.Message)
  }
}

function Get-BridgeCandidates {
  $list = New-Object System.Collections.ArrayList
  if (-not (Test-Path -LiteralPath $script:BridgeStorePath)) { return $list }
  $st = $null
  try { $st = [IO.File]::ReadAllText($script:BridgeStorePath, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return $list }
  if (-not $st) { return $list }
  if ($st.keys.yhw_garden) {
    try {
      $g = [string]$st.keys.yhw_garden | ConvertFrom-Json
      foreach ($p in $g.PSObject.Properties) {
        $nm = [string]$p.Name
        [void]$list.Add([pscustomobject]@{ rid = ('garden-' + $nm); label = ('诗词花 · ' + $nm) })
      }
    } catch { }
  }
  if ($st.keys.yhw_records) {
    try {
      $r = [string]$st.keys.yhw_records | ConvertFrom-Json
      foreach ($it in @($r)) {
        if (-not $it.id) { continue }
        $lab = '日常花 · ' + [string]$it.id
        if ($it.colorName) { $lab = '日常花 · ' + [string]$it.colorName }
        if ($it.shape) { $lab = $lab + ' · ' + [string]$it.shape }
        [void]$list.Add([pscustomobject]@{ rid = [string]$it.id; label = $lab })
      }
    } catch { }
  }
  return $list
}

function Bind-WebFlower {
  $f = $script:Flowers[$script:FlowerIndex]
  $cands = Get-BridgeCandidates
  if ($cands.Count -eq 0) {
    Show-Bubble "网页里还没有花 · 先去院子种一朵。" 3400
    return
  }
  $w = New-Object System.Windows.Window
  $w.Title = "把「$($f.Name)」绑到网页里的哪朵花"
  $w.Width = 380
  $w.Height = 320
  $w.WindowStartupLocation = 'CenterOwner'
  $w.ResizeMode = 'NoResize'
  $w.Topmost = $true
  try { $w.Owner = $script:Window } catch { }
  $w.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#FAF7F0')

  $panel = New-Object System.Windows.Controls.StackPanel
  $panel.Margin = [System.Windows.Thickness]::new(14)

  $tip = New-Object System.Windows.Controls.TextBlock
  $tip.Text = '同步后这朵花的水/肥/听花会与网页双向保持一致。'
  $tip.FontSize = 12
  $tip.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#7A6A58')
  $tip.TextWrapping = 'Wrap'
  $tip.Margin = [System.Windows.Thickness]::new(0, 0, 0, 8)
  [void]$panel.Children.Add($tip)

  $lb = New-Object System.Windows.Controls.ListBox
  $lb.Height = 200
  foreach ($c in $cands) {
    $li = New-Object System.Windows.Controls.ListBoxItem
    $li.Content = $c.label
    $li.Tag = $c.rid
    [void]$lb.Items.Add($li)
  }
  [void]$panel.Children.Add($lb)

  $row = New-Object System.Windows.Controls.StackPanel
  $row.Orientation = 'Horizontal'
  $row.HorizontalAlignment = 'Right'
  $row.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)

  $btnCancel = New-Object System.Windows.Controls.Button
  $btnCancel.Content = '取消'
  $btnCancel.Width = 76
  $btnCancel.Margin = [System.Windows.Thickness]::new(0, 0, 8, 0)
  $btnCancel.Add_Click({ $script:BindPick = $null; $w.DialogResult = $false })

  $btnOk = New-Object System.Windows.Controls.Button
  $btnOk.Content = '绑定'
  $btnOk.Width = 76
  $btnOk.Add_Click({
    if ($lb.SelectedItem) { $script:BindPick = [string]$lb.SelectedItem.Tag } else { $script:BindPick = $null }
    $w.DialogResult = $true
  })

  [void]$row.Children.Add($btnCancel)
  [void]$row.Children.Add($btnOk)
  [void]$panel.Children.Add($row)
  $w.Content = $panel

  $script:BindPick = $null
  [void]$w.ShowDialog()
  if ($script:BindPick) {
    $f | Add-Member -NotePropertyName webId -NotePropertyValue $script:BindPick -Force
    $f | Add-Member -NotePropertyName webName -NotePropertyValue $script:BindPick -Force
    Save-Garden
    $script:BridgeLastStamp = ''
    Sync-FlowersFromBridge
    Show-Flower
    Show-Bubble "已绑定 · 水位和网页同步了。" 3000
    Write-BridgeLog ("绑定 " + $f.Name + " -> " + $script:BindPick)
  }
}
