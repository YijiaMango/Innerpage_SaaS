#Requires -Version 5.1
param(
  [string]$App = "",
  [string]$Url = "",
  [switch]$ReadOnly,
  [switch]$List
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

$RedirectsRoot = Join-Path $root "redirects"
$TargetUrlPattern = "TARGET_URL:\s*`"([^`"]*)`""
$TargetUrlReplacePattern = "TARGET_URL:\s*`"[^`"]*`""

function Get-RedirectApps {
  # APP folder: #name = published; others = WIP. Published first.
  $publishedOrder = @("imaginator", "weather")
  if (-not (Test-Path -LiteralPath $RedirectsRoot)) { return @() }
  $names = @(
    Get-ChildItem -LiteralPath $RedirectsRoot -Directory -Force |
      Where-Object {
        (Test-Path -LiteralPath (Join-Path $_.FullName "redirect.config.js"))
      } |
      ForEach-Object { $_.Name }
  )
  $published = New-Object System.Collections.Generic.List[string]
  foreach ($id in $publishedOrder) {
    if ($names -contains $id) { [void]$published.Add($id) }
  }
  $rest = @(
    $names |
      Where-Object { $publishedOrder -notcontains $_ } |
      Sort-Object
  )
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($x in $published) { [void]$out.Add($x) }
  foreach ($x in $rest) { [void]$out.Add($x) }
  return ,$out.ToArray()
}

function Resolve-ConfigPath([string]$appName) {
  Join-Path $RedirectsRoot (Join-Path $appName "redirect.config.js")
}

if ($List) {
  foreach ($name in (Get-RedirectApps)) { Write-Output $name }
  exit 0
}

$app = $App.Trim().Trim("\/")
if ($app.StartsWith("redirects/", [StringComparison]::OrdinalIgnoreCase) -or
    $app.StartsWith("redirects\", [StringComparison]::OrdinalIgnoreCase)) {
  $app = $app.Substring(10).Trim("\/")
}
if (-not $app) { throw "Please specify -App" }

$config = Resolve-ConfigPath $app
if (-not (Test-Path -LiteralPath $config)) {
  $hint = (Get-RedirectApps) -join ", "
  throw "Missing $config (available: $hint)"
}

$raw = Get-Content -LiteralPath $config -Raw -Encoding UTF8
$m = [regex]::Match($raw, $TargetUrlPattern)
if (-not $m.Success) {
  throw "TARGET_URL not found in $config"
}

$current = $m.Groups[1].Value
if ($ReadOnly) {
  Write-Output $current
  exit 0
}

$url = $Url.Trim().Trim('"')
if ($url -notmatch '^https?://') {
  throw "URL must start with http:// or https://"
}
if ($url -eq $current) {
  Write-Output ("UNCHANGED|" + $current)
  exit 0
}

$replacement = "TARGET_URL: `"$url`""
$updated = [regex]::Replace($raw, $TargetUrlReplacePattern, $replacement, 1)
[System.IO.File]::WriteAllText(
  $config,
  $updated.TrimEnd() + [Environment]::NewLine,
  [System.Text.UTF8Encoding]::new($false)
)
Write-Output ("UPDATED|" + $url)