# bridge-selftest.ps1 - 互通服务的回归自检（独立于桌宠运行）
# 用法: powershell -NoProfile -STA -ExecutionPolicy Bypass -File bridge-selftest.ps1
# 期望: 最后一行 BRIDGE TEST OK 12/12
$ErrorActionPreference = 'Stop'
$script:Root = $PSScriptRoot
$script:Server = Join-Path $script:Root 'bridge-server.ps1'
$script:StateDir = Join-Path $env:TEMP ('shilv-bridge-selftest-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$script:Port = 17960
$script:Procs = @()
$script:Pass = 0
$script:Total = 0

function Remove-Tree([string]$path) {
  try {
    if (-not (Test-Path $path)) { return }
    Get-ChildItem -LiteralPath $path -Recurse -Force | ForEach-Object { try { $_.Attributes = 'Normal' } catch { } }
    Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue
  } catch { }
}

function Check([string]$name, [bool]$cond, [string]$detail = '') {
  $script:Total++
  if ($cond) { $script:Pass++; Write-Output ("  OK   " + $name) }
  else { Write-Output ("  FAIL " + $name + "  " + $detail) }
}

function Invoke-Bridge([string]$method, [string]$url, [string]$body = '') {
  $req = [Net.HttpWebRequest]::Create($url)
  $req.Method = $method
  $req.AllowAutoRedirect = $false
  $req.Timeout = 8000
  $req.KeepAlive = $false
  $req.Proxy = $null
  if ($body -ne '') {
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $req.ContentType = 'text/plain'
    $req.ContentLength = $bytes.Length
    $s = $req.GetRequestStream()
    $s.Write($bytes, 0, $bytes.Length)
    $s.Close()
  }
  $res = $null
  try { $res = $req.GetResponse() } catch [Net.WebException] { $res = $_.Exception.Response }
  $status = 0; $text = ''; $location = ''; $allowOrigin = ''
  if ($res) {
    $status = [int]$res.StatusCode
    $location = [string]$res.Headers['Location']
    $allowOrigin = [string]$res.Headers['Access-Control-Allow-Origin']
    try {
      $reader = New-Object IO.StreamReader($res.GetResponseStream(), [Text.Encoding]::UTF8)
      $text = $reader.ReadToEnd()
      $reader.Close()
    } catch { }
    $res.Close()
  }
  return @{ status = $status; text = $text; location = $location; allowOrigin = $allowOrigin }
}

function Start-TestServer([int]$port, [string]$stateDir, [string]$htmlPath = '') {
  $argsLine = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $script:Server + '" -Port ' + $port + ' -StateDir "' + $stateDir + '"'
  if ($htmlPath -ne '') { $argsLine += ' -HtmlPath "' + $htmlPath + '"' }
  $p = Start-Process powershell.exe -ArgumentList $argsLine -WindowStyle Hidden -PassThru
  $script:Procs += $p.Id
  return $p.Id
}

function Wait-Health([int]$port, [int]$tries = 80) {
  for ($i = 0; $i -lt $tries; $i++) {
    try {
      $r = Invoke-Bridge 'GET' ("http://127.0.0.1:" + $port + "/api/health")
      if ($r.status -eq 200 -and $r.text.Contains('"ok":true')) { return $r }
    } catch { }
    Start-Sleep -Milliseconds 150
  }
  return $null
}

function Stop-TestServers {
  foreach ($id in $script:Procs) { try { Get-Process -Id $id -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue } catch { } }
  $script:Procs = @()
}

# ---------------------------------------------------------------
Write-Output ("临时数据目录: " + $script:StateDir)
New-Item -ItemType Directory -Force -Path $script:StateDir | Out-Null
$fixture = Join-Path $script:StateDir 'fixture.html'
[IO.File]::WriteAllText($fixture, '<!doctype html><html><head><title>t</title></head><body>hi</body></html>', (New-Object Text.UTF8Encoding($false)))

try {
  Write-Output '启动服务…'
  Start-TestServer $script:Port $script:StateDir $fixture | Out-Null
  $h = Wait-Health $script:Port
  Check '服务启动 /api/health' ($null -ne $h) 'no health'
  if ($null -eq $h) { throw '服务没起来' }

  $hdr = Invoke-Bridge 'GET' ("http://127.0.0.1:" + $script:Port + "/api/health")
  Check 'CORS 头' ($hdr.allowOrigin -eq '*') ("got '" + $hdr.allowOrigin + "'")

  $emp = Invoke-Bridge 'GET' ("http://127.0.0.1:" + $script:Port + "/yard")
  Check '空库 /yard 直接打开' ($emp.status -eq 200) ("status=" + $emp.status + " loc=" + $emp.location)

  $base = "http://127.0.0.1:" + $script:Port
  $r1 = Invoke-Bridge 'POST' ($base + '/api/set') '{"key":"yhw_yard","value":"{\"garden-lan\":{\"water\":1,\"wCount\":1,\"wDay\":\"2026-12-06\"}}"}'
  $r2 = Invoke-Bridge 'POST' ($base + '/api/set') '{"key":"yhw_yard","value":"{\"garden-lan\":{\"water\":4,\"wCount\":4,\"listen\":2,\"lastWater\":1760000000000,\"wDay\":\"2026-12-06\"}}"}'
  $r3 = Invoke-Bridge 'POST' ($base + '/api/set') '{"key":"yhw_yard","value":"{\"garden-lan\":{\"water\":2,\"wCount\":2,\"listen\":0,\"wDay\":\"2026-12-06\"}}"}'
  $store = (Invoke-Bridge 'GET' ($base + '/api/store')).text | ConvertFrom-Json
  $yard = $store.keys.yhw_yard | ConvertFrom-Json
  Check '同日取最大值(4)' ([int]$yard.'garden-lan'.water -eq 4) ("water=" + $yard.'garden-lan'.water)
  Check '同日水位回退不生效' ($r3.text.Contains('"changed":false')) $r3.text
  $r4 = Invoke-Bridge 'POST' ($base + '/api/set') '{"key":"yhw_yard","value":"{\"garden-lan\":{\"water\":0,\"wCount\":0,\"wDay\":\"2026-12-07\"}}"}'
  $storeAfter4 = (Invoke-Bridge 'GET' ($base + '/api/store')).text | ConvertFrom-Json
  $yard4 = $storeAfter4.keys.yhw_yard | ConvertFrom-Json
  Check '跨日覆盖(0)' ([int]$yard4.'garden-lan'.water -eq 0) ("water=" + $yard4.'garden-lan'.water)
  Check '跨日仍保留 listen 最大值 2' ([int]$yard4.'garden-lan'.listen -eq 2) ("listen=" + $yard4.'garden-lan'.listen)

  $c = Invoke-Bridge 'POST' ($base + '/api/care') '{"rid":"garden-ju","care":{"water":3,"wCount":3,"wDay":"2026-12-06","listen":1}}'
  $store2 = (Invoke-Bridge 'GET' ($base + '/api/store')).text | ConvertFrom-Json
  $yard2 = $store2.keys.yhw_yard | ConvertFrom-Json
  Check '/api/care 写入新花' ([int]$yard2.'garden-ju'.water -eq 3) $c.text

  $yardPage = Invoke-Bridge 'GET' ($base + '/yard')
  Check '/yard 200 + 注入 shim' ($yardPage.status -eq 200 -and $yardPage.text.Contains('__DSH_BRIDGE__') -and $yardPage.text.Length -gt 1000) ("status=" + $yardPage.status + " len=" + $yardPage.text.Length)

  $fav = Invoke-Bridge 'GET' ($base + '/favicon.ico')
  Check 'favicon 404' ($fav.status -eq 404) ("status=" + $fav.status)

  $imp = Invoke-Bridge 'POST' ($base + '/api/import') '{"mode":"merge","keys":{"yhw_yard":"{\"garden-lan\":{\"water\":5,\"wCount\":5,\"wDay\":\"2026-12-08\"}}","sl_econ_v1":"{\"notes\":41}"}}'
  $store3 = (Invoke-Bridge 'GET' ($base + '/api/store')).text | ConvertFrom-Json
  Check '导入合并' ($imp.text.Contains('"ok":true') -and [string]$store3.keys.sl_econ_v1 -match '41') $imp.text
  Check '导入只删指定键' ($store3.keys.yhw_records -eq $null -and [string]$store3.keys.sl_econ_v1 -ne '') ''

  $rev = [int]$store3.rev
  Stop-TestServers
  Start-Sleep -Milliseconds 500
  Start-TestServer $script:Port $script:StateDir $fixture | Out-Null
  $h2 = Wait-Health $script:Port
  $store4 = (Invoke-Bridge 'GET' ($base + '/api/store')).text | ConvertFrom-Json
  Check '重启后数据仍在' ($null -ne $h2 -and [int]$store4.rev -ge $rev -and [string]$store4.keys.sl_econ_v1 -match '41') ("rev=" + $store4.rev)

  Start-TestServer $script:Port $script:StateDir $fixture | Out-Null
  Start-Sleep -Milliseconds 800
  $alt = Wait-Health ($script:Port + 1) 20
  $cfg = Get-Content (Join-Path $script:StateDir 'bridge.json') -Raw | ConvertFrom-Json
  Check '端口占用顺延 +1' ($null -ne $alt -and [int]$cfg.port -eq ($script:Port + 1)) ("cfg=" + $cfg.port)
  $script:Procs | ForEach-Object { try { Get-Process -Id $_ -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue } catch { } }
  $script:Procs = @()
}
finally {
  Stop-TestServers
  Start-Sleep -Milliseconds 300
  Remove-Tree $script:StateDir
}

Write-Output ''
if ($script:Pass -eq $script:Total) { Write-Output ("BRIDGE TEST OK " + $script:Pass + "/" + $script:Total); exit 0 }
Write-Output ("BRIDGE TEST FAILED " + $script:Pass + "/" + $script:Total); exit 1
