# bridge-server.ps1 - local HTTP bridge between the Shilv web page and the desktop pet
# UTF-8 BOM required. Runs hidden, single writer of %APPDATA%\ShilvKanban\shilv-store.json
param(
  [int]$Port = 0,
  [int]$ParentPid = 0,
  [string]$HtmlPath = '',
  [string]$StateDir = ''
)

$ErrorActionPreference = 'Stop'
$script:Root = $PSScriptRoot
if ($StateDir) { $script:StateDir = $StateDir } else { $script:StateDir = Join-Path $env:APPDATA 'ShilvKanban' }
if (-not (Test-Path $script:StateDir)) { New-Item -ItemType Directory -Force -Path $script:StateDir | Out-Null }
$script:StoreFile = Join-Path $script:StateDir 'shilv-store.json'
$script:ConfigFile = Join-Path $script:StateDir 'bridge.json'
$script:LogFile = Join-Path $script:StateDir 'bridge.log'
$script:ShimFile = Join-Path $script:Root 'lib\bridge-shim.js'

function Write-BridgeLog([string]$msg) {
  try {
    if ((Test-Path $script:LogFile) -and ((Get-Item $script:LogFile).Length -gt 262144)) {
      Move-Item -Force $script:LogFile ($script:LogFile + '.1')
    }
    $line = ('{0} {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $msg)
    Add-Content -Path $script:LogFile -Value $line -Encoding UTF8
  } catch { }
}

# ---------------- config ----------------
function Read-Config {
  $c = @{ port = 17877; html = ''; autoStart = $true }
  if (Test-Path $script:ConfigFile) {
    try {
      $j = Get-Content -Raw -Encoding UTF8 $script:ConfigFile | ConvertFrom-Json
      if ($null -ne $j.port) { $c.port = [int]$j.port }
      if ($j.html) { $c.html = [string]$j.html }
      if ($null -ne $j.autoStart) { $c.autoStart = [bool]$j.autoStart }
    } catch { Write-BridgeLog "config parse failed: $_" }
  }
  return $c
}
function Save-Config($c) {
  try { ($c | ConvertTo-Json -Depth 4) | Set-Content -Path $script:ConfigFile -Encoding UTF8 } catch { }
}

# ---------------- store ----------------
$script:Store = @{ rev = 0; savedAt = (Get-Date).ToString('o'); keys = @{} }

function Load-Store {
  if (-not (Test-Path $script:StoreFile)) { return }
  try {
    $raw = [IO.File]::ReadAllText($script:StoreFile, [Text.Encoding]::UTF8)
    $j = $raw | ConvertFrom-Json
    $keys = @{}
    if ($j.keys) { foreach ($p in $j.keys.PSObject.Properties) { $keys[$p.Name] = [string]$p.Value } }
    $script:Store = @{ rev = [int]$j.rev; savedAt = [string]$j.savedAt; keys = $keys }
    Write-BridgeLog ("store loaded rev={0} keys={1}" -f $script:Store.rev, $script:Store.keys.Count)
  } catch {
    Write-BridgeLog ("store corrupt: {0}" -f $_)
    $bak = $script:StoreFile + '.bak'
    try { Move-Item -Force $script:StoreFile ($script:StoreFile + '.corrupt') } catch { }
    if (Test-Path $bak) {
      try {
        $raw = [IO.File]::ReadAllText($bak, [Text.Encoding]::UTF8)
        $j = $raw | ConvertFrom-Json
        $keys = @{}
        if ($j.keys) { foreach ($p in $j.keys.PSObject.Properties) { $keys[$p.Name] = [string]$p.Value } }
        $script:Store = @{ rev = [int]$j.rev; savedAt = [string]$j.savedAt; keys = $keys }
        Write-BridgeLog 'store restored from .bak'
      } catch { Write-BridgeLog 'store .bak also unreadable, starting empty' }
    }
  }
}

function Save-Store {
  $script:Store.rev = [int]$script:Store.rev + 1
  $script:Store.savedAt = (Get-Date).ToString('o')
  $obj = [ordered]@{ rev = $script:Store.rev; savedAt = $script:Store.savedAt; keys = $script:Store.keys }
  $json = $obj | ConvertTo-Json -Depth 6 -Compress
  $tmp = $script:StoreFile + '.tmp'
  [IO.File]::WriteAllText($tmp, $json, (New-Object Text.UTF8Encoding($false)))
  if (Test-Path $script:StoreFile) {
    try { Copy-Item -Force $script:StoreFile ($script:StoreFile + '.bak') } catch { }
  }
  Move-Item -Force $tmp $script:StoreFile
}

function Get-Key([string]$k) {
  if ($script:Store.keys.ContainsKey($k)) { return [string]$script:Store.keys[$k] }
  return $null
}
function Set-Key([string]$k, $v) {
  if ($null -eq $v) { [void]$script:Store.keys.Remove($k); return }
  $script:Store.keys[$k] = [string]$v
}

# ---------------- yard / care merge ----------------
function To-EpochMs($v) {
  if ($null -eq $v) { return 0 }
  if ($v -is [double] -or $v -is [int] -or $v -is [long]) { return [double]$v }
  $s = [string]$v
  if ($s -match '^\d+(\.\d+)?$') { return [double]$s }
  try { return [double]([DateTimeOffset]::Parse($s).ToUnixTimeMilliseconds()) } catch { return 0 }
}

function Merge-Care($cur, $inc) {
  $out = @{ water = 0; fert = 0; listen = 0; wDay = ''; wCount = 0; fDay = ''; fCount = 0; lastWater = $null }
  if ($cur) { foreach ($p in $cur.PSObject.Properties) { $out[$p.Name] = $p.Value } }
  if (-not $inc) { return $out }
  $cDay = [string]$out['wDay']
  $iDay = ''
  if ($null -ne $inc.wDay) { $iDay = [string]$inc.wDay }
  if ($iDay -and $iDay -gt $cDay) {
    $out['wDay'] = $iDay
    $out['water'] = [int]$inc.water
    $out['wCount'] = [int]$inc.wCount
    if ($null -ne $inc.lastWater) { $out['lastWater'] = $inc.lastWater }
  } elseif ($iDay -and $iDay -eq $cDay) {
    $out['water'] = [Math]::Max([int]$out['water'], [int]$inc.water)
    $out['wCount'] = [Math]::Max([int]$out['wCount'], [int]$inc.wCount)
    if ($null -ne $inc.lastWater -and (To-EpochMs $inc.lastWater) -gt (To-EpochMs $out['lastWater'])) { $out['lastWater'] = $inc.lastWater }
  } elseif ($iDay) {
    $out['water'] = [Math]::Max([int]$out['water'], [int]$inc.water)
    $out['wCount'] = [Math]::Max([int]$out['wCount'], [int]$inc.wCount)
  }
  $cF = [string]$out['fDay']
  $iF = ''
  if ($null -ne $inc.fDay) { $iF = [string]$inc.fDay }
  if ($iF -and $iF -gt $cF) {
    $out['fDay'] = $iF
    $out['fert'] = [int]$inc.fert
    $out['fCount'] = [int]$inc.fCount
  } elseif ($iF -and $iF -eq $cF) {
    $out['fert'] = [Math]::Max([int]$out['fert'], [int]$inc.fert)
    $out['fCount'] = [Math]::Max([int]$out['fCount'], [int]$inc.fCount)
  } elseif ($iF) {
    $out['fert'] = [Math]::Max([int]$out['fert'], [int]$inc.fert)
    $out['fCount'] = [Math]::Max([int]$out['fCount'], [int]$inc.fCount)
  }
  $out['listen'] = [Math]::Max([int]$out['listen'], [int]$inc.listen)
  return $out
}

function Merge-YardJson([string]$curJson, [string]$incJson) {
  $cur = @{}; $inc = @{}
  if ($curJson) { try { $o = $curJson | ConvertFrom-Json; foreach ($p in $o.PSObject.Properties) { $cur[$p.Name] = $p.Value } } catch { } }
  if ($incJson) { try { $o = $incJson | ConvertFrom-Json; foreach ($p in $o.PSObject.Properties) { $inc[$p.Name] = $p.Value } } catch { } }
  $out = @{}
  foreach ($k in $cur.Keys) { $out[$k] = $cur[$k] }
  foreach ($k in $inc.Keys) {
    if ($out.ContainsKey($k)) { $out[$k] = Merge-Care $out[$k] $inc[$k] }
    else { $out[$k] = $inc[$k] }
  }
  return ($out | ConvertTo-Json -Depth 8 -Compress)
}

function Merge-KeyValue([string]$key, [string]$cur, [string]$incText) {
  if ($key -eq 'yhw_yard') { return (Merge-YardJson $cur $incText) }
  return $incText
}

# ---------------- http helpers ----------------
function Read-Request($stream) {
  $buf = New-Object byte[] 16384
  $ms = New-Object System.IO.MemoryStream
  $stream.ReadTimeout = 8000
  while ($true) {
    $n = $stream.Read($buf, 0, $buf.Length)
    if ($n -le 0) { break }
    $ms.Write($buf, 0, $n)
    $arr = $ms.ToArray()
    $text = [Text.Encoding]::UTF8.GetString($arr)
    $idx = $text.IndexOf("`r`n`r`n")
    if ($idx -ge 0) {
      $headLen = [Text.Encoding]::UTF8.GetByteCount($text.Substring(0, $idx + 4))
      $head = $text.Substring(0, $idx)
      $body = ''
      if ($arr.Length -gt $headLen) { $body = [Text.Encoding]::UTF8.GetString($arr, $headLen, $arr.Length - $headLen) }
      $cl = 0
      $m = [regex]::Match($head, '(?im)^Content-Length:\s*(\d+)')
      if ($m.Success) { $cl = [int]$m.Groups[1].Value }
      while ([Text.Encoding]::UTF8.GetByteCount($body) -lt $cl) {
        $n2 = $stream.Read($buf, 0, $buf.Length)
        if ($n2 -le 0) { break }
        $ms.Write($buf, 0, $n2)
        $arr = $ms.ToArray()
        $body = [Text.Encoding]::UTF8.GetString($arr, $headLen, $arr.Length - $headLen)
      }
      $lines = $head -split "`r`n"
      $parts = $lines[0] -split ' '
      return @{ method = $parts[0]; path = $parts[1]; head = $head; body = $body }
    }
    if ($ms.Length -gt 4194304) { break }
  }
  return $null
}

function Send-Response($stream, [int]$status, [string]$type, [byte[]]$body, [hashtable]$extra) {
  $reason = 'OK'
  switch ($status) { 200 { $reason = 'OK' } 204 { $reason = 'No Content' } 302 { $reason = 'Found' } 404 { $reason = 'Not Found' } 400 { $reason = 'Bad Request' } }
  $sb = New-Object Text.StringBuilder
  [void]$sb.Append("HTTP/1.1 $status $reason`r`n")
  [void]$sb.Append("Content-Type: $type`r`n")
  [void]$sb.Append("Content-Length: $($body.Length)`r`n")
  [void]$sb.Append("Access-Control-Allow-Origin: *`r`n")
  [void]$sb.Append("Access-Control-Allow-Headers: content-type`r`n")
  [void]$sb.Append("Access-Control-Allow-Methods: GET, POST, OPTIONS`r`n")
  [void]$sb.Append("Cache-Control: no-store`r`n")
  [void]$sb.Append("Connection: close`r`n")
  if ($extra) { foreach ($k in $extra.Keys) { [void]$sb.Append("${k}: $($extra[$k])`r`n") } }
  [void]$sb.Append("`r`n")
  $headBytes = [Text.Encoding]::ASCII.GetBytes($sb.ToString())
  $stream.Write($headBytes, 0, $headBytes.Length)
  if ($body.Length -gt 0) { $stream.Write($body, 0, $body.Length) }
  $stream.Flush()
}

function Json-Bytes($obj) { return , ([Text.Encoding]::UTF8.GetBytes(($obj | ConvertTo-Json -Depth 8 -Compress))) }
function Text-Bytes([string]$s) { return , ([Text.Encoding]::UTF8.GetBytes($s)) }

# ---------------- html / shim ----------------
$script:YardHtml = $null
function Build-YardHtml {
  if ($script:YardHtml) { return $script:YardHtml }
  $cfg = Read-Config
  $path = $cfg.html
  if (-not $path -or -not (Test-Path $path)) {
    throw "html not found: $path"
  }
  $raw = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
  $shim = [IO.File]::ReadAllText($script:ShimFile, [Text.Encoding]::UTF8)
  $block = "<script>`r`n" + $shim + "`r`n</script>"
  $idx = $raw.IndexOf('</head>')
  if ($idx -ge 0) { $html = $raw.Substring(0, $idx) + $block + $raw.Substring($idx) }
  else { $html = $block + $raw }
  $script:YardHtml = $html
  Write-BridgeLog ("yard html cached {0} chars from {1}" -f $html.Length, $path)
  return $script:YardHtml
}

$script:ImportPage = @'
<!doctype html><html lang="zh"><head><meta charset="utf-8"><title>拾律 · 数据迁移</title>
<style>
body{font-family:"Microsoft YaHei",sans-serif;background:#f6f2e9;color:#2b3b33;margin:0;padding:36px}
.card{max-width:760px;margin:0 auto;background:#fff;border:1px solid #e3dccb;border-radius:16px;padding:28px 32px;box-shadow:0 10px 30px rgba(80,70,40,.08)}
h1{font-size:22px;margin:0 0 10px}p{line-height:1.75;font-size:14px}
textarea{width:100%;height:220px;font-family:Consolas,monospace;font-size:12px;border:1px solid #ddd3bd;border-radius:10px;padding:10px;box-sizing:border-box}
button{background:#4b6b54;color:#fff;border:0;border-radius:10px;padding:10px 18px;font-size:14px;cursor:pointer;margin:10px 8px 0 0}
button.ghost{background:#eee6d5;color:#4b6b54}
#out{margin-top:12px;font-size:13px;color:#7a6a45;white-space:pre-wrap}
.ok{color:#2f7d4f}.bad{color:#b4462f}
</style></head><body><div class="card">
<h1>把旧数据迁进共享存储</h1>
<p>共享存储目前是空的。先双击桌宠目录里的 <b>导入旧数据.html</b>（会自动读取旧页面的 localStorage 并提交），或者把导出的 JSON 粘贴到下面。</p>
<p>已经迁移过、只想覆盖一次：勾选下方按钮再提交。</p>
<textarea id="ta" placeholder='{"yhw_yard":"{...}","yhw_records":"[...]","sl_econ_v1":"{...}"}'></textarea>
<div><button id="go">合并导入</button><button id="goR" class="ghost">覆盖导入</button><a href="/yard"><button class="ghost">直接进院子</button></a></div>
<div id="out"></div>
<script>
function send(mode){var t=document.getElementById('ta').value.trim();var out=document.getElementById('out');
 if(!t){out.textContent='先把 JSON 粘贴进来。';return;}
 var o;try{o=JSON.parse(t)}catch(e){out.textContent='JSON 解析失败：'+e.message;return;}
 var keys={};if(o.keys){keys=o.keys}else{for(var k in o){if(typeof o[k]==='string')keys[k]=o[k];else keys[k]=JSON.stringify(o[k])}}
 fetch('/api/import',{method:'POST',headers:{'Content-Type':'text/plain'},body:JSON.stringify({mode:mode,keys:keys})})
  .then(function(r){return r.json()}).then(function(r){out.className='ok';out.textContent='导入 '+r.imported+' 个键，rev='+r.rev+'。'}).
  catch(function(e){out.className='bad';out.textContent='失败：'+e.message})}
document.getElementById('go').onclick=function(){send('merge')};
document.getElementById('goR').onclick=function(){send('replace')};
</script></div></body></html>
'@

# ---------------- request dispatch ----------------
function Handle-Request($req) {
  $method = $req.method
  $path = $req.path
  if ($path -and $path.Contains('?')) { $path = $path.Substring(0, $path.IndexOf('?')) }
  if ($path -ne '/api/health') { Write-BridgeLog ("req " + $method + " " + $req.path) }
  if ($method -eq 'OPTIONS') { return @{ status = 204; type = 'text/plain'; body = (Text-Bytes '') } }

  switch ($path) {
    '/' { return @{ status = 302; type = 'text/plain'; body = (Text-Bytes ''); extra = @{ Location = '/yard' } } }
    '/favicon.ico' { return @{ status = 404; type = 'text/plain'; body = (Text-Bytes 'no') } }
  }

  if ($path -eq '/api/health') {
    return @{ status = 200; type = 'application/json'; body = (Json-Bytes @{ ok = $true; rev = [int]$script:Store.rev; port = $script:Port; pid = $PID; parent = $ParentPid }) }
  }
  if ($path -eq '/api/store') {
    return @{ status = 200; type = 'application/json'; body = (Json-Bytes @{ rev = [int]$script:Store.rev; keys = $script:Store.keys }) }
  }
  if ($path -eq '/api/set' -and $method -eq 'POST') {
    try { $body = $req.body | ConvertFrom-Json } catch { return @{ status = 400; type = 'application/json'; body = (Json-Bytes @{ ok = $false; error = 'bad json' }) } }
    $key = [string]$body.key
    $val = $null
    if ($null -ne $body.value) { $val = [string]$body.value }
    $cur = Get-Key $key
    $changed = $false
    if ($null -eq $val) {
      if ($null -ne $cur) { Set-Key $key $null; Save-Store; $changed = $true }
      return @{ status = 200; type = 'application/json'; body = (Json-Bytes @{ rev = [int]$script:Store.rev; changed = $changed; value = $null }) }
    }
    $merged = Merge-KeyValue $key $cur $val
    if ($merged -ne $cur) { Set-Key $key $merged; Save-Store; $changed = $true }
    return @{ status = 200; type = 'application/json'; body = (Json-Bytes @{ rev = [int]$script:Store.rev; changed = $changed; value = $merged }) }
  }
  if ($path -eq '/api/care' -and $method -eq 'POST') {
    try { $body = $req.body | ConvertFrom-Json } catch { return @{ status = 400; type = 'application/json'; body = (Json-Bytes @{ ok = $false }) } }
    $rid = [string]$body.rid
    $yardJson = Get-Key 'yhw_yard'
    $yard = @{}
    if ($yardJson) { try { $o = $yardJson | ConvertFrom-Json; foreach ($p in $o.PSObject.Properties) { $yard[$p.Name] = $p.Value } } catch { } }
    $cur = $null
    if ($yard.ContainsKey($rid)) { $cur = $yard[$rid] }
    $yard[$rid] = Merge-Care $cur $body.care
    Set-Key 'yhw_yard' ($yard | ConvertTo-Json -Depth 8 -Compress)
    Save-Store
    return @{ status = 200; type = 'application/json'; body = (Json-Bytes @{ rev = [int]$script:Store.rev; care = $yard[$rid] }) }
  }
  if ($path -eq '/api/import' -and $method -eq 'POST') {
    try { $body = $req.body | ConvertFrom-Json } catch { return @{ status = 400; type = 'application/json'; body = (Json-Bytes @{ ok = $false }) } }
    $mode = [string]$body.mode
    $n = 0
    foreach ($p in $body.keys.PSObject.Properties) {
      $k = $p.Name
      $v = [string]$p.Value
      if ($mode -eq 'replace' -or -not $script:Store.keys.ContainsKey($k) -or $k -eq 'yhw_yard') {
        $cur = Get-Key $k
        if ($k -eq 'yhw_yard' -and $cur) { Set-Key $k (Merge-YardJson $cur $v) } else { Set-Key $k $v }
        $n = $n + 1
      }
    }
    Save-Store
    Write-BridgeLog ("import mode={0} keys={1} rev={2}" -f $mode, $n, $script:Store.rev)
    return @{ status = 200; type = 'application/json'; body = (Json-Bytes @{ ok = $true; imported = $n; rev = [int]$script:Store.rev }) }
  }
  if ($path -eq '/api/clear' -and $method -eq 'POST') {
    $script:Store.keys = @{}
    Save-Store
    return @{ status = 200; type = 'application/json'; body = (Json-Bytes @{ ok = $true; rev = [int]$script:Store.rev }) }
  }
  if ($path -eq '/import') {
    $doc = Join-Path $script:Root '导入旧数据.html'
    if (Test-Path -LiteralPath $doc) {
      try {
        return @{ status = 200; type = 'text/html; charset=utf-8'; body = (Text-Bytes ([IO.File]::ReadAllText($doc, [Text.Encoding]::UTF8))) }
      } catch { }
    }
    return @{ status = 200; type = 'text/html; charset=utf-8'; body = (Text-Bytes $script:ImportPage) }
  }
  if ($path -eq '/yard') {
    try {
      $html = Build-YardHtml
      return @{ status = 200; type = 'text/html; charset=utf-8'; body = (Text-Bytes $html) }
    } catch {
      Write-BridgeLog "yard build failed: $_"
      return @{ status = 500; type = 'text/plain; charset=utf-8'; body = (Text-Bytes ("院子打不开：" + $_)) }
    }
  }
  return @{ status = 404; type = 'text/plain'; body = (Text-Bytes 'not found') }
}

# ---------------- main ----------------
Load-Store
$cfg = Read-Config
if ($Port -le 0) { $Port = [int]$cfg.port }
if ($HtmlPath) { $cfg.html = $HtmlPath }
if (-not $cfg.html -or -not (Test-Path $cfg.html)) {
  $cand = @(
    (Join-Path $script:Root '拾律-v7.8-园林.html'),
    (Join-Path $script:Root '拾律-v7.8-园林(2).html')
  )
  foreach ($c in $cand) { if (Test-Path $c) { $cfg.html = $c; break } }
  if (-not $cfg.html -and (Test-Path $env:SHILV_HTML)) { $cfg.html = $env:SHILV_HTML }
}
if (-not $cfg.html -or -not (Test-Path $cfg.html)) { Write-BridgeLog 'no html configured'; }

$listener = $null
$started = 0
for ($try = 0; $try -lt 10; $try++) {
  $p = $Port + $try
  try {
    $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $p)
    $l.Start()
    $listener = $l
    $started = $p
    break
  } catch { }
}
if (-not $listener) { Write-BridgeLog ("cannot bind port {0}+" -f $Port); exit 2 }
$script:Port = $started
$cfg.port = $started
Save-Config $cfg
Write-BridgeLog ("bridge listening on {0} pid={1} html={2}" -f $started, $PID, $cfg.html)

try { Build-YardHtml | Out-Null } catch { Write-BridgeLog "warm-up failed: $_" }

$lastParentCheck = Get-Date
while ($true) {
  if ($ParentPid -gt 0) {
    if (((Get-Date) - $lastParentCheck).TotalSeconds -ge 3) {
      $lastParentCheck = Get-Date
      $alive = $false
      try { $alive = [bool](Get-Process -Id $ParentPid -ErrorAction SilentlyContinue) } catch { }
      if (-not $alive) { Write-BridgeLog "parent $ParentPid gone, exiting"; break }
    }
  }
  $client = $null
  try { $client = $listener.AcceptTcpClient() } catch { continue }
  try {
    $stream = $client.GetStream()
    $req = Read-Request $stream
    if ($req) {
      $res = Handle-Request $req
      Send-Response $stream $res.status $res.type $res.body $res.extra
    }
  } catch {
    Write-BridgeLog ("request error: {0}" -f $_)
  } finally {
    try { $client.Close() } catch { }
  }
}
try { $listener.Stop() } catch { }
