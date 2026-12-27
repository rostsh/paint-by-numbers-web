# Runs page-test.html in Chrome and Edge at the same time, without a window. This script is the web server for
# them, and the page sends its results back to it.
[CmdletBinding()]
param([int]$Seconds = 90)      # the time limit
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('page-test-' + [Guid]::NewGuid().ToString('N'))
$types = @{ '.html' = 'text/html; charset=utf-8'; '.json' = 'application/json'; '.jpg' = 'image/jpeg' }
$browsers = [ordered]@{
  Chrome = "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
  Edge   = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
}

# Answers one request. A result goes into $results under the name of the browser.
function Send-Answer($Context) {
  $request = $Context.Request; $response = $Context.Response
  try {
    if ($request.HttpMethod -eq 'POST') {
      $reader = New-Object IO.StreamReader $request.InputStream, ([Text.Encoding]::UTF8)
      $results[$request.Url.Query.TrimStart('?')] = $reader.ReadToEnd()
    } else {
      $path = [IO.Path]::GetFullPath((Join-Path $root ([Uri]::UnescapeDataString($request.Url.AbsolutePath).TrimStart('/'))))
      if ($path.StartsWith("$root\") -and [IO.File]::Exists($path)) {
        $bytes = [IO.File]::ReadAllBytes($path)
        $response.ContentType = "$($types[[IO.Path]::GetExtension($path)])"
        $response.OutputStream.Write($bytes, 0, $bytes.Length)
      } else { $response.StatusCode = 404 }
    }
    $response.Close()
  } catch [Net.HttpListenerException] { }      # the browser no longer wants the answer
}

$probe = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0      # finds a free port
$probe.Start(); $port = $probe.LocalEndpoint.Port; $probe.Stop()
$server = New-Object Net.HttpListener
$server.Prefixes.Add("http://localhost:$port/")
$processes = @{}
$results = @{}
try {
  $server.Start()
  foreach ($name in $browsers.Keys) {
    if (-not (Test-Path $browsers[$name])) { "skipped  $name is not installed"; continue }
    # The browsers speak Spanish, so that a page that ignores the browser's language does not pass.
    $arguments = '--headless=new', '--disable-gpu', '--no-first-run', '--accept-lang=es-MX,es', "--user-data-dir=`"$scratch\$name`"",
      "http://localhost:$port/tests/page-test.html?$name"
    [void][IO.Directory]::CreateDirectory("$scratch\$name")
    $processes[$name] = Start-Process $browsers[$name] -ArgumentList $arguments -PassThru `
      -RedirectStandardOutput "$scratch\$name.out" -RedirectStandardError "$scratch\$name.err"
  }
  $end = (Get-Date).AddSeconds($Seconds)
  $next = $server.GetContextAsync()
  while ($results.Count -lt $processes.Count -and (Get-Date) -lt $end) {
    if (-not $next.AsyncWaitHandle.WaitOne(200)) { continue }
    Send-Answer $next.Result
    $next = $server.GetContextAsync()
  }
} finally {
  $server.Close()
  foreach ($process in $processes.Values) { if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force } }
  for ($i = 0; $i -lt 40 -and (Test-Path $scratch); $i++) {      # the browsers let go of their files a little later
    Remove-Item $scratch -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $scratch) { Start-Sleep -Milliseconds 250 }
  }
}

$failed = -not $processes.Count
foreach ($name in $processes.Keys) {
  "--- $name"
  if ($results.ContainsKey($name)) { $results[$name] } else { "FAILED  no result within $Seconds seconds" }
  if ($results[$name] -notmatch '(?m)^DONE [1-9]\d* passed, 0 failed') { $failed = $true }
}
if ($failed) { exit 1 }
