# Builds the picture catalog of the page: reads catalog\pictures.json and the kits it names, and writes the
# thumbnails and one catalog.<language>.json per language. README.md says how to add a picture.
# If anything is wrong, it says what, writes nothing and exits with 1.
[CmdletBinding()]
param([string]$Catalog)      # the catalog folder, by default the one beside this script
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

if (-not $Catalog) { $Catalog = Join-Path $PSScriptRoot 'catalog' }
$Catalog = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Catalog)
$kinds = 'painting', 'drawing', 'photograph'
$genres = 'history', 'portrait', 'everyday', 'landscape', 'animals', 'still-life'
$utf8 = New-Object Text.UTF8Encoding $false
$invariant = [Globalization.CultureInfo]::InvariantCulture

# ---------------------------------------------------------------- kits

# PowerShell 7 has to be told where the basic types live.
$assemblies = @([Drawing.Bitmap].Assembly.Location, [Drawing.PointF].Assembly.Location) | Select-Object -Unique
if ($PSVersionTable.PSVersion.Major -ge 6) { $assemblies += 'System.Runtime', 'System.Collections', 'System.Private.CoreLib' }
Add-Type -ReferencedAssemblies $assemblies -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;

public static class CatalogKit
{
    // Version 3 stores an arc as whole-number steps from point to point.
    public static double[] FromSteps(double[] arc, double unit)
    {
        for (int i = 2; i < arc.Length; i++) arc[i] += arc[i - 2];
        for (int i = 0; i < arc.Length; i++) arc[i] *= unit;
        return arc;
    }

    // The length of an arc without the parts that run along the edge of the picture.
    public static double Length(double[] a, double width, double height)
    {
        double length = 0, px = a[0], py = a[1];
        for (int i = 2; i < a.Length; i += 6)
            for (int k = 1; k <= 8; k++)
            {
                double t = k / 8.0, u = 1 - t, b0 = u * u * u, b1 = 3 * u * u * t, b2 = 3 * u * t * t, b3 = t * t * t;
                double x = b0 * a[i - 2] + b1 * a[i] + b2 * a[i + 2] + b3 * a[i + 4];
                double y = b0 * a[i - 1] + b1 * a[i + 1] + b2 * a[i + 3] + b3 * a[i + 5];
                bool frame = Math.Max(px, x) <= 0.6 || Math.Min(px, x) >= width - 0.6
                          || Math.Max(py, y) <= 0.6 || Math.Min(py, y) >= height - 0.6;
                if (!frame) length += Math.Sqrt((x - px) * (x - px) + (y - py) * (y - py));
                px = x; py = y;
            }
        return length;
    }

    // The outline of a region. An entry below 0 stands for arc -entry - 1, followed backwards.
    public static GraphicsPath Outline(double[][] arcs, int[][] rings)
    {
        GraphicsPath path = new GraphicsPath(FillMode.Alternate);
        foreach (int[] ring in rings)
        {
            path.StartFigure();
            foreach (int entry in ring)
            {
                double[] arc = arcs[entry < 0 ? -entry - 1 : entry];
                PointF[] points = new PointF[arc.Length / 2];
                for (int i = 0; i < points.Length; i++)
                {
                    int from = entry < 0 ? points.Length - 1 - i : i;
                    points[i] = new PointF((float)arc[2 * from], (float)arc[2 * from + 1]);
                }
                path.AddBeziers(points);
            }
            path.CloseFigure();
        }
        return path;
    }
}
'@

function Get-Arcs($Kit) {
  $arcs = New-Object 'double[][]' $Kit.arcs.Count
  for ($i = 0; $i -lt $arcs.Length; $i++) {
    $arcs[$i] = [double[]]$Kit.arcs[$i]
    if ($Kit.version -eq 3) { $arcs[$i] = [CatalogKit]::FromSteps($arcs[$i], $Kit.unit) }
  }
  return , $arcs
}

# How laborious a picture is: the length of all lines between regions, in sides of a square of the same area.
function Get-Score($Kit, [double[][]]$Arcs) {
  $width = [double]$Kit.picture.width; $height = [double]$Kit.picture.height; $length = 0.0
  foreach ($arc in $Arcs) { $length += [CatalogKit]::Length($arc, $width, $height) }
  return [Math]::Round($length / [Math]::Sqrt($width * $height), 1, [MidpointRounding]::AwayFromZero)
}

function Get-Level([double]$Score) {
  if ($Score -lt 90) { return 'easy' }
  if ($Score -lt 140) { return 'medium' }
  return 'hard'
}

# The finished painting as a JPEG with 480 pixels on the longer side.
function Get-Thumbnail($Kit, [double[][]]$Arcs) {
  $width = [double]$Kit.picture.width; $height = [double]$Kit.picture.height
  $scale = 480 / [Math]::Max($width, $height)
  $picture = New-Object Drawing.Bitmap ([Math]::Max(1, [int]($width * $scale))), ([Math]::Max(1, [int]($height * $scale)))
  $canvas = [Drawing.Graphics]::FromImage($picture)
  $regions = @()
  try {
    $canvas.Clear([Drawing.Color]::White)
    $canvas.SmoothingMode = 'AntiAlias'
    $canvas.PixelOffsetMode = 'Half'
    $canvas.ScaleTransform([single]($picture.Width / $width), [single]($picture.Height / $height))
    $colors = @{}
    foreach ($paint in $Kit.paints) { $colors["$($paint.number)"] = $paint.color }
    $regions = @(foreach ($region in $Kit.regions) {
      $color = $region.color      # a grey region of version 2 has no paint
      if ($null -ne $region.paint) { $color = $colors["$($region.paint)"] }
      [pscustomobject]@{ Path = [CatalogKit]::Outline($Arcs, [int[][]]$region.rings); Color = [Drawing.ColorTranslator]::FromHtml($color) }
    })
    # Regions that meet cover the pixels of their border only partly, so white would shine through. An edge in
    # the colour of each region, drawn first, prevents that.
    foreach ($region in $regions) {
      $pen = New-Object Drawing.Pen $region.Color, ([single](2 / $scale))
      $pen.LineJoin = 'Round'
      $canvas.DrawPath($pen, $region.Path); $pen.Dispose()
    }
    foreach ($region in $regions) {
      $brush = New-Object Drawing.SolidBrush $region.Color
      $canvas.FillPath($brush, $region.Path); $brush.Dispose()
    }
    $jpeg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
    $settings = New-Object Drawing.Imaging.EncoderParameters 1
    $settings.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]85)
    $stream = New-Object IO.MemoryStream
    $picture.Save($stream, $jpeg, $settings)
    return [pscustomobject]@{ Width = $picture.Width; Height = $picture.Height; Bytes = $stream.ToArray() }
  } finally {
    foreach ($region in $regions) { $region.Path.Dispose() }
    $canvas.Dispose(); $picture.Dispose()
  }
}

# ---------------------------------------------------------------- the list

function Read-Json([string]$Path) { return [IO.File]::ReadAllText($Path, $utf8) | ConvertFrom-Json }

$problems = New-Object Collections.Generic.List[string]
function Stop-OnProblems {
  if (-not $problems.Count) { return }
  'The catalog was not built:'
  foreach ($problem in $problems) { "  $problem" }
  exit 1
}

# The texts of a name, artist or collection by language code, or $null if there is no English one.
function Get-Texts($Value, [string]$What, [string]$Id) {
  $texts = @{}
  if ($Value -is [Management.Automation.PSCustomObject]) {
    foreach ($property in $Value.PSObject.Properties) {
      if ($property.Name -cnotmatch '^[a-z]{2,3}(-[A-Za-z0-9]+)*$') { $problems.Add("${Id}: '$($property.Name)' in $What is not a language code") }
      elseif ("$($property.Value)".Trim()) { $texts[$property.Name] = "$($property.Value)" }
    }
  }
  if ($texts.ContainsKey('en')) { return $texts }
  $problems.Add("${Id}: $What needs an English text, as in { ""en"": ""..."" }")
}

$listFile = Join-Path $Catalog 'pictures.json'
$list = @()
try { $list = Read-Json $listFile; $list = @($list) }
catch { $problems.Add("$listFile cannot be read: $($_.Exception.Message)"); Stop-OnProblems }

$kitFolder = Join-Path $Catalog 'kits'
$kitFiles = @()
if (Test-Path -LiteralPath $kitFolder) { $kitFiles = @(Get-ChildItem -LiteralPath $kitFolder -Filter *.json -File | ForEach-Object { $_.Name }) }
$kits = @{}
$ids = @{}
$number = 0
$entries = @(foreach ($item in $list) {
  $number++
  $id = "$($item.id)"
  if (-not $id) { $id = "entry $number"; $problems.Add("${id}: the id is missing") }
  elseif ($id -cnotmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { $problems.Add("${id}: an id has only lower-case letters, digits and single hyphens") }
  elseif ($ids.ContainsKey($id)) { $problems.Add("${id}: the id is used more than once") }
  $ids[$id] = $true
  if ($kinds -cnotcontains $item.kind) { $problems.Add("${id}: the kind is '$($item.kind)', but has to be one of $($kinds -join ', ')") }
  if ($genres -cnotcontains $item.genre) { $problems.Add("${id}: the genre is '$($item.genre)', but has to be one of $($genres -join ', ')") }
  $time = [DateTime]::MinValue
  if (-not [DateTime]::TryParseExact("$($item.added)", 'yyyy-MM-dd HH:mm', $invariant, 'None', [ref]$time)) {
    $problems.Add("${id}: the time of adding is '$($item.added)', but has to be one such as 2026-12-28 18:08")
  }
  $name = Get-Texts $item.name 'name' $id
  $artist = @{}
  if ($null -ne $item.artist) { $artist = Get-Texts $item.artist 'artist' $id }
  $collection = @{}
  if ($null -ne $item.collection) { $collection = Get-Texts $item.collection 'collection' $id }

  $file = "$($item.kit)"
  if ($file -cnotmatch '^[A-Za-z0-9._-]+\.json$') { $problems.Add("${id}: the kit '$file' is not the plain name of a .json file") }
  elseif ($kitFiles -cnotcontains $file) {      # GitHub tells upper from lower case, Windows does not
    $similar = $kitFiles | Where-Object { $_ -eq $file }
    if ($similar) { $problems.Add("${id}: the kit file is named $similar, the list says $file") }
    else { $problems.Add("${id}: there is no $file in $kitFolder") }
  }
  elseif (-not $kits.ContainsKey($file)) {
    try { $kits[$file] = Read-Json (Join-Path $kitFolder $file) }
    catch { $kits[$file] = $null; $problems.Add("${id}: $file cannot be read: $($_.Exception.Message)") }
    $kit = $kits[$file]
    if ($kit -and $kit.format -cne 'paint-kit') { $problems.Add("${id}: $file is not a kit file") }
    elseif ($kit -and 2, 3 -notcontains $kit.version) { $problems.Add("${id}: $file has kit version $($kit.version), only 2 and 3 are supported") }
  }
  [pscustomobject]@{ Id = $id; File = $file; Kind = $item.kind; Genre = $item.genre; Added = $item.added; Name = $name; Artist = $artist; Collection = $collection
    Kit = $null; Score = 0; Thumbnail = $null }
})
if (-not $entries.Count) { $problems.Add("$listFile has no entries") }
Stop-OnProblems

# ---------------------------------------------------------------- everything is worked out before a file is written

foreach ($entry in $entries) {
  try {
    $entry.Kit = $kits[$entry.File]
    $arcs = Get-Arcs $entry.Kit
    $entry.Score = Get-Score $entry.Kit $arcs
    $entry.Thumbnail = Get-Thumbnail $entry.Kit $arcs
  } catch { $problems.Add("$($entry.Id): $($entry.File) is damaged: $($_.Exception.Message)") }
}
Stop-OnProblems

function ConvertTo-JsonString([string]$Text) {      # ConvertTo-Json writes differently in 5.1 and 7
  $escape = { param($m) if ('"', '\' -contains $m.Value) { '\' + $m.Value } else { '\u{0:x4}' -f [int][char]$m.Value } }
  return '"' + [regex]::Replace($Text, '[\x00-\x1f"\\]', $escape) + '"'
}

$languages = @($entries | ForEach-Object { $_.Name.Keys; $_.Artist.Keys; $_.Collection.Keys } | Sort-Object -Unique)
$missing = New-Object Collections.Generic.List[string]
$catalogs = @{}
foreach ($language in $languages) {
  $lines = foreach ($entry in $entries) {
    $text = @{}
    foreach ($what in 'Name', 'Artist', 'Collection') {
      $texts = $entry.$what
      $text[$what] = "$($texts['en'])"
      if ($texts.ContainsKey($language)) { $text[$what] = $texts[$language] }
      elseif ($texts.Count) { $missing.Add("$($entry.Id): no $($what.ToLower()) in '$language', the English one is used") }
    }
    '{"id":' + (ConvertTo-JsonString $entry.Id) + ',"name":' + (ConvertTo-JsonString $text.Name) +
      ',"artist":' + (ConvertTo-JsonString $text.Artist) + ',"kind":' + (ConvertTo-JsonString $entry.Kind) +
      ',"genre":' + (ConvertTo-JsonString $entry.Genre) + ',"collection":' + (ConvertTo-JsonString $text.Collection) +
      ',"added":' + (ConvertTo-JsonString $entry.Added) +
      ',"paints":' + @($entry.Kit.paints).Count + ',"complexity":"' + (Get-Level $entry.Score) +
      '","score":' + $entry.Score.ToString('0.0', $invariant) + ',"kit":' + (ConvertTo-JsonString "kits/$($entry.File)") +
      ',"thumb":' + (ConvertTo-JsonString "thumbs/$($entry.Id).jpg") +
      ',"width":' + $entry.Thumbnail.Width + ',"height":' + $entry.Thumbnail.Height + '}'
  }
  $catalogs["catalog.$language.json"] = '{"format":"paint-catalog","version":1,"language":"' + $language +
    '","pictures":[' + "`n" + ($lines -join ",`n") + "`n]}`n"
}

# ---------------------------------------------------------------- writing

$thumbFolder = Join-Path $Catalog 'thumbs'
[void][IO.Directory]::CreateDirectory($thumbFolder)
foreach ($entry in $entries) { [IO.File]::WriteAllBytes((Join-Path $thumbFolder "$($entry.Id).jpg"), $entry.Thumbnail.Bytes) }
foreach ($file in $catalogs.Keys) { [IO.File]::WriteAllText((Join-Path $Catalog $file), $catalogs[$file], $utf8) }

foreach ($entry in $entries) {
  '{0,-24} {1,3} paints  {2,6}  {3}' -f $entry.Id, @($entry.Kit.paints).Count, $entry.Score.ToString('0.0', $invariant), (Get-Level $entry.Score)
}
$missing
foreach ($file in $kitFiles) { if (-not $kits.ContainsKey($file)) { "Warning: no entry uses kits\$file" } }
$old = @(Get-ChildItem -LiteralPath $thumbFolder -Filter *.jpg -File | Where-Object { -not $ids.ContainsKey($_.BaseName) }) +
  @(Get-ChildItem -LiteralPath $Catalog -Filter catalog.*.json -File | Where-Object { -not $catalogs.ContainsKey($_.Name) })
foreach ($file in $old) { Remove-Item -LiteralPath $file.FullName; "Deleted $($file.Name), which nothing uses any more" }
"$($entries.Count) pictures, languages: $($languages -join ', ')"
