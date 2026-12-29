# Tests build-catalog.ps1 with made-up kits, in Windows PowerShell 5.1 and, where it is installed, in PowerShell 7.
[CmdletBinding()]
param([string]$Only)      # test this program only, powershell or pwsh; without it both are tested at the same time
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$build = Join-Path (Split-Path $PSScriptRoot) 'build-catalog.ps1'
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('catalog-test-' + [Guid]::NewGuid().ToString('N'))
$utf8 = New-Object Text.UTF8Encoding $false
$invariant = [Globalization.CultureInfo]::InvariantCulture
$script:failed = 0
$script:passed = 0

# ---------------------------------------------------------------- made-up kits

# An arc of one straight curve, in the notation of the kit version.
function Get-Line([int]$Version, [double]$X0, [double]$Y0, [double]$X1, [double]$Y1) {
  $points = foreach ($i in 0..3) {
    [int][Math]::Round(100 * ($X0 + ($X1 - $X0) * $i / 3))
    [int][Math]::Round(100 * ($Y0 + ($Y1 - $Y0) * $i / 3))
  }
  if ($Version -eq 3) {
    for ($i = 7; $i -ge 2; $i--) { $points[$i] -= $points[$i - 2] }
    return '[' + ($points -join ',') + ']'
  }
  return '[' + (($points | ForEach-Object { ($_ / 100).ToString('0.##', $invariant) }) -join ',') + ']'
}

# A kit with vertical lines from edge to edge. In a picture of 1000 x 1000 its score is the number of lines.
function New-StripeKit([int]$Lines, [int]$Version = 3, [int]$Width = 1000, [int]$Height = 1000, [switch]$GreyFirst) {
  $x = @(0) + @(foreach ($i in 1..$Lines) { [Math]::Round($Width * $i / ($Lines + 1), 2) }) + @($Width)
  $arcs = New-Object Collections.Generic.List[string]
  foreach ($i in 1..$Lines) { $arcs.Add((Get-Line $Version $x[$i] 0 $x[$i] $Height)) }
  foreach ($i in 0..$Lines) {
    $arcs.Add((Get-Line $Version $x[$i] 0 $x[$i + 1] 0))
    $arcs.Add((Get-Line $Version $x[$i + 1] $Height $x[$i] $Height))
  }
  $arcs.Add((Get-Line $Version 0 $Height 0 0))
  $arcs.Add((Get-Line $Version $Width 0 $Width $Height))
  $regions = foreach ($i in 0..$Lines) {
    $right = $i; if ($i -eq $Lines) { $right = 3 * $Lines + 3 }
    $left = -$i; if ($i -eq 0) { $left = 3 * $Lines + 2 }
    $kind = 'numbered'; $paint = 1 + $i % 2; $color = @('#ff0000', '#0000ff')[$i % 2]
    if ($GreyFirst -and $i -eq 0) { $kind = 'grey'; $paint = 'null'; $color = '#404040' }
    '{"id":' + $i + ',"kind":"' + $kind + '","paint":' + $paint + ',"color":"' + $color +
      '","rings":[[' + ($Lines + 2 * $i) + ',' + $right + ',' + ($Lines + 2 * $i + 1) + ',' + $left + ']]}'
  }
  return '{"format":"paint-kit","version":' + $Version + ',"picture":{"width":' + $Width + ',"height":' + $Height +
    '},"unit":0.01,"paints":[{"number":1,"color":"#ff0000"},{"number":2,"color":"#0000ff"}],"arcs":[' +
    ($arcs -join ',') + '],"regions":[' + ($regions -join ',') + ']}'
}

# ---------------------------------------------------------------- running the command

function New-Catalog([string]$Name, [string]$List, [hashtable]$Kits = @{}) {
  $folder = Join-Path $scratch $Name
  [void][IO.Directory]::CreateDirectory("$folder\kits")
  [IO.File]::WriteAllText("$folder\pictures.json", $List, $utf8)
  foreach ($file in $Kits.Keys) { [IO.File]::WriteAllText("$folder\kits\$file", $Kits[$file], $utf8) }
  return $folder
}

function Invoke-Build([string]$Shell, [string]$Folder, [string]$Culture = '') {
  $before = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'      # Windows PowerShell turns error output of a program into errors
  if ($Culture) {
    $command = "& { [Threading.Thread]::CurrentThread.CurrentCulture = '$Culture'; & '$build' -Catalog '$Folder'; exit `$LASTEXITCODE }"
    $text = & $Shell -NoProfile -ExecutionPolicy Bypass -Command $command 2>&1 | Out-String -Width 4096
  } else {
    $text = & $Shell -NoProfile -ExecutionPolicy Bypass -File $build -Catalog $Folder 2>&1 | Out-String -Width 4096
  }
  $ErrorActionPreference = $before
  return [pscustomobject]@{ Code = $LASTEXITCODE; Text = $text }
}

function Read-Text([string]$Path) { return [IO.File]::ReadAllText($Path, $utf8) }
function Read-Pictures([string]$Folder, [string]$Language = 'en') {
  $data = Read-Text "$Folder\catalog.$Language.json" | ConvertFrom-Json
  return $data.pictures
}
function Get-Snapshot([string]$Folder) {
  return (Get-ChildItem $Folder -Recurse -File | Sort-Object FullName | ForEach-Object {
    $_.FullName.Substring($Folder.Length) + ' ' + [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([IO.File]::ReadAllBytes($_.FullName)))
  }) -join "`n"
}

function Assert-Equal($Actual, $Expected, [string]$What) {
  if ("$Actual" -cne "$Expected") { throw "${What}: expected '$Expected', got '$Actual'" }
}
function Assert-Holds([string]$Text, [string]$Part, [string]$What) {
  if ($Text.IndexOf($Part, [StringComparison]::Ordinal) -lt 0) { throw "${What}: '$Part' is missing in: $Text" }
}
function Assert-Color([Drawing.Bitmap]$Picture, [int]$X, [int]$Y, [int]$R, [int]$G, [int]$B) {
  $c = $Picture.GetPixel($X, $Y)
  if ([Math]::Max([Math]::Abs($c.R - $R), [Math]::Max([Math]::Abs($c.G - $G), [Math]::Abs($c.B - $B))) -gt 12) {
    throw "pixel ($X, $Y): expected $R $G $B, got $($c.R) $($c.G) $($c.B)"
  }
}
function Assert-Built($Run) { if ($Run.Code -ne 0) { throw "exit code $($Run.Code): $($Run.Text)" } }

function Test-Case([string]$Name, [scriptblock]$Body) {
  try { & $Body; $script:passed++; "ok      $Name" }
  catch { $script:failed++; "FAILED  $Name - $($_.Exception.Message)" }
}

$plain = '"added":"2026-12-28 18:08","kind":"painting","genre":"landscape","name":{"en":"Lines"}'
$languages = '[{"id":"both","kit":"a.json","added":"2026-12-26 14:58","kind":"painting","genre":"landscape","settings":"-keep 2","collection":{"en":"Fields","uk":"\u041f\u043e\u043b\u044f"},"name":{"en":"Rye","uk":"\u0416\u0438\u0442\u043e"},"artist":{"en":"Shishkin","uk":"\u0428\u0438\u0448\u043a\u0456\u043d"}},' +
  '{"id":"english","kit":"a.json","added":"2026-12-28 18:08","kind":"drawing","genre":"still-life","name":{"en":"Only English"},"artist":{"en":"Someone"}}]'

# ---------------------------------------------------------------- the tests

$shells = @('powershell')
if (Get-Command pwsh -ErrorAction SilentlyContinue) { $shells += 'pwsh' }

try {
  $jobs = @()
  if (-not $Only) {
    $self = $PSCommandPath
    $jobs = @(foreach ($shell in $shells) { Start-Job { & $using:self -Only $using:shell } })
  }
  foreach ($shell in @($Only | Where-Object { $_ })) {
    Test-Case "$shell score and levels" {
      $list = (89, 90, 139, 140 | ForEach-Object { '{"id":"k' + $_ + '","kit":"' + $_ + '.json",' + $plain + '}' }) -join ','
      $kits = @{}; foreach ($n in 89, 90, 139, 140) { $kits["$n.json"] = New-StripeKit $n }
      $folder = New-Catalog "$shell-score" "[$list]" $kits
      Assert-Built (Invoke-Build $shell $folder)
      $text = Read-Text "$folder\catalog.en.json"
      foreach ($score in '89.0', '90.0', '139.0', '140.0') { Assert-Holds $text ('"score":' + $score) 'catalog' }
      $pictures = Read-Pictures $folder
      Assert-Equal (($pictures | ForEach-Object { $_.complexity }) -join ' ') 'easy medium medium hard' 'levels'
      Assert-Equal (($pictures | ForEach-Object { $_.id }) -join ' ') 'k89 k90 k139 k140' 'order'
      Assert-Equal $pictures[0].paints 2 'paints'
      Assert-Equal $pictures[0].kit 'kits/89.json' 'kit'
      Assert-Equal $pictures[0].thumb 'thumbs/k89.jpg' 'thumb'
      $data = $text | ConvertFrom-Json
      Assert-Equal "$($data.format) $($data.version) $($data.language)" 'paint-catalog 1 en' 'head'
    }

    Test-Case "$shell version 2" {
      $folder = New-Catalog "$shell-v2" ('[{"id":"old","kit":"old.json",' + $plain + '}]') @{ 'old.json' = (New-StripeKit 90 2) }
      Assert-Built (Invoke-Build $shell $folder)
      Assert-Holds (Read-Text "$folder\catalog.en.json") '"score":90.0' 'catalog'
    }

    Test-Case "$shell thumbnail" {
      $folder = New-Catalog "$shell-thumb" ('[{"id":"four","kit":"k.json",' + $plain + '}]') @{ 'k.json' = (New-StripeKit 3 3 1000 500) }
      Assert-Built (Invoke-Build $shell $folder)
      $entry = @(Read-Pictures $folder)[0]
      Assert-Equal "$($entry.width) $($entry.height)" '480 240' 'size in the catalog'
      $bytes = [IO.File]::ReadAllBytes("$folder\thumbs\four.jpg")
      Assert-Equal "$($bytes[0]) $($bytes[1])" '255 216' 'start of a JPEG'
      $picture = New-Object Drawing.Bitmap "$folder\thumbs\four.jpg"
      try {
        Assert-Equal "$($picture.Width) $($picture.Height)" '480 240' 'size of the picture'
        Assert-Color $picture 60 120 255 0 0
        Assert-Color $picture 180 120 0 0 255
      } finally { $picture.Dispose() }
    }

    Test-Case "$shell grey without paint" {
      $folder = New-Catalog "$shell-grey" ('[{"id":"grey","kit":"k.json",' + $plain + '}]') @{ 'k.json' = (New-StripeKit 1 2 -GreyFirst) }
      Assert-Built (Invoke-Build $shell $folder)
      $picture = New-Object Drawing.Bitmap "$folder\thumbs\grey.jpg"
      try { Assert-Color $picture 120 240 64 64 64; Assert-Color $picture 360 240 0 0 255 } finally { $picture.Dispose() }
    }

    Test-Case "$shell every mistake at once" {
      $list = '[{"id":"twice","kit":"k.json",' + $plain + '},{"id":"twice","kit":"k.json",' + $plain + '},' +
        '{"id":"Bad Id","kit":"k.json",' + $plain + '},{"id":"a-sketch","kit":"k.json","added":"2026-12-28 18:08","kind":"sketch","genre":"history","name":{"en":"S"}},' +
        '{"id":"nameless","kit":"k.json","added":"2026-12-28 18:08","kind":"painting","genre":"portrait","name":{"uk":"S"}},{"id":"no-kit","kit":"gone.json",' + $plain + '},' +
        '{"id":"too-old","kit":"v1.json",' + $plain + '},{"id":"no-genre","kit":"k.json","added":"2026-12-28 18:08","kind":"painting","name":{"en":"S"}},' +
        '{"id":"odd-genre","kit":"k.json","added":"2026-12-28 18:08","kind":"painting","genre":"seascape","name":{"en":"S"}},' +
        '{"id":"odd-collection","kit":"k.json","collection":{"uk":"S"},' + $plain + '},' +
        '{"id":"undated","kit":"k.json","kind":"painting","genre":"history","name":{"en":"S"}},' +
        '{"id":"no-such-day","kit":"k.json","added":"2026-02-30 10:00","kind":"painting","genre":"history","name":{"en":"S"}},' +
        '{"id":"no-time","kit":"k.json","added":"2026-12-28","kind":"painting","genre":"history","name":{"en":"S"}}]'
      $folder = New-Catalog "$shell-wrong" $list @{ 'k.json' = (New-StripeKit 1); 'v1.json' = (New-StripeKit 1).Replace('"version":3', '"version":1') }
      $before = Get-Snapshot $folder
      $run = Invoke-Build $shell $folder
      Assert-Equal $run.Code 1 'exit code'
      foreach ($part in 'twice', 'Bad Id', 'sketch', 'nameless', 'gone.json', 'v1.json', 'no-genre', 'seascape', 'odd-collection', 'undated', '2026-02-30 10:00', 'no-time') { Assert-Holds $run.Text $part 'output' }
      Assert-Equal (Get-Snapshot $folder) $before 'files'
    }

    Test-Case "$shell broken list" {
      $folder = New-Catalog "$shell-broken" '[ {'
      $run = Invoke-Build $shell $folder
      Assert-Equal $run.Code 1 'exit code'
      Assert-Holds $run.Text 'pictures.json' 'output'
    }

    Test-Case "$shell a damaged kit leaves the old catalog alone" {
      $list = '[{"id":"good","kit":"k.json",' + $plain + '},{"id":"damaged","kit":"bad.json",' + $plain + '}]'
      $folder = New-Catalog "$shell-damaged" $list @{ 'k.json' = (New-StripeKit 1); 'bad.json' = (New-StripeKit 1).Replace('"rings":[[1,0', '"rings":[[99,0') }
      [IO.File]::WriteAllText("$folder\catalog.en.json", 'old', $utf8)
      $before = Get-Snapshot $folder
      $run = Invoke-Build $shell $folder
      Assert-Equal $run.Code 1 'exit code'
      Assert-Holds $run.Text 'damaged' 'output'
      Assert-Equal (Get-Snapshot $folder) $before 'files'
    }

    Test-Case "$shell case of the file name" {
      $folder = New-Catalog "$shell-case" ('[{"id":"rye","kit":"Rye.json",' + $plain + '}]') @{ 'rye.json' = (New-StripeKit 1) }
      $run = Invoke-Build $shell $folder
      Assert-Equal $run.Code 1 'exit code'
      Assert-Holds $run.Text 'Rye.json' 'output'
      Assert-Holds $run.Text 'rye.json' 'output'
    }

    Test-Case "$shell languages" {
      $folder = New-Catalog "$shell-languages" $languages @{ 'a.json' = (New-StripeKit 2) }
      $run = Invoke-Build $shell $folder
      Assert-Built $run
      Assert-Equal ((Read-Pictures $folder 'en' | ForEach-Object { $_.name }) -join '|') 'Rye|Only English' 'English names'
      Assert-Equal ((Read-Pictures $folder 'uk' | ForEach-Object { $_.name }) -join '|') ((-join [char[]](0x416, 0x438, 0x442, 0x43e)) + '|Only English') 'other names'
      Assert-Equal ((Read-Pictures $folder 'en' | ForEach-Object { "$($_.genre) $($_.collection)" }) -join '|') 'landscape Fields|still-life ' 'genres and collections'
      Assert-Holds (Read-Text "$folder\catalog.uk.json") '"added":"2026-12-26 14:58"' 'time of adding'
      Assert-Equal @(Read-Pictures $folder 'uk')[0].collection (-join [char[]](0x41f, 0x43e, 0x43b, 0x44f)) 'other collection'
      Assert-Holds (Read-Text "$folder\catalog.uk.json") '"language":"uk"' 'catalog'
      $missing = @($run.Text -split "`r?`n" | Where-Object { $_ -match '\buk\b' -and $_ -match 'english' })
      if (-not $missing.Count) { throw "the missing translation is not named in: $($run.Text)" }
      if ((Read-Text "$folder\catalog.en.json").Contains('settings')) { throw 'the settings were copied' }
    }

    Test-Case "$shell no artist, no collection" {
      $folder = New-Catalog "$shell-artist" ('[{"id":"nobody","kit":"k.json",' + $plain + '}]') @{ 'k.json' = (New-StripeKit 1) }
      Assert-Built (Invoke-Build $shell $folder)
      Assert-Holds (Read-Text "$folder\catalog.en.json") '"artist":""' 'catalog'
      Assert-Holds (Read-Text "$folder\catalog.en.json") '"collection":""' 'catalog'
    }

    Test-Case "$shell odd letters" {
      $name = "O'Neil & " + '"Caf' + [char]0xe9 + '" <b>' + [char]0x416 + ' \ /'
      $written = $name.Replace('\', '\\').Replace('"', '\"')
      $folder = New-Catalog "$shell-letters" ('[{"id":"odd","kit":"k.json","added":"2026-12-28 18:08","kind":"painting","genre":"animals","name":{"en":"' + $written + '"}}]') @{ 'k.json' = (New-StripeKit 1) }
      Assert-Built (Invoke-Build $shell $folder)
      Assert-Equal @(Read-Pictures $folder)[0].name $name 'name'
    }

    Test-Case "$shell clean-up" {
      $folder = New-Catalog "$shell-clean" ('[{"id":"stays","kit":"k.json",' + $plain + '}]') @{ 'k.json' = (New-StripeKit 1); 'unused.json' = (New-StripeKit 1) }
      [void][IO.Directory]::CreateDirectory("$folder\thumbs")
      foreach ($old in 'thumbs\old.jpg', 'catalog.xx.json') { [IO.File]::WriteAllText("$folder\$old", 'old') }
      $run = Invoke-Build $shell $folder
      Assert-Built $run
      Assert-Equal "$(Test-Path "$folder\thumbs\old.jpg") $(Test-Path "$folder\catalog.xx.json")" 'False False' 'old files'
      Assert-Equal "$(Test-Path "$folder\kits\unused.json") $(Test-Path "$folder\thumbs\stays.jpg")" 'True True' 'kept files'
      foreach ($part in 'old.jpg', 'catalog.xx.json', 'unused.json') { Assert-Holds $run.Text $part 'output' }
    }

    Test-Case "$shell decimal comma" {
      $folder = New-Catalog "$shell-comma" ('[{"id":"comma","kit":"k.json",' + $plain + '}]') @{ 'k.json' = (New-StripeKit 90 2) }
      Assert-Built (Invoke-Build $shell $folder 'de-DE')
      Assert-Holds (Read-Text "$folder\catalog.en.json") '"score":90.0' 'catalog'
    }
  }

  if ($Only) { }
  elseif ($shells.Count -lt 2) { 'skipped  same bytes: PowerShell 7 is not installed' }
  else {
    Test-Case 'same bytes from both versions' {
      $results = foreach ($shell in $shells) {
        $folder = New-Catalog "$shell-bytes" $languages @{ 'a.json' = (New-StripeKit 5) }
        Assert-Built (Invoke-Build $shell $folder)
        Get-Snapshot $folder
      }
      Assert-Equal @($results[0] -split "`n").Count 6 'number of files'
      Assert-Equal $results[1] $results[0] 'files'
    }
  }
  foreach ($job in $jobs) {
    $lines = @(Receive-Job $job -Wait | Where-Object { $_ -notmatch '^\d+ passed' })
    $lines
    $script:passed += @($lines -match '^ok ').Count
    $script:failed += @($lines -match '^FAILED ').Count
    if (-not @($lines -match '^ok ').Count) { $script:failed++; "FAILED  no result from a test run: $($job.State)" }
  }
} finally {
  if ($jobs) { $jobs | Remove-Job -Force }
  if (Test-Path $scratch) { Remove-Item $scratch -Recurse -Force }
}

"$script:passed passed, $script:failed failed"
if ($script:failed -or -not $script:passed) { exit 1 }
