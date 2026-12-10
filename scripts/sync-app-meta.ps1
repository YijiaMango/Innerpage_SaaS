#Requires -Version 5.1
<#
.SYNOPSIS
  以 APP/*/app.json 為準，同步 catalog.json、redirects/<id>/app.json、各 HTML 內 v.YYMMDD，
  並把最新的 YYMMDD_*.html 檔名改成目前版本（連同 app.json path）。
  redirects 獨有、無本機 APP 的入口（如 chatroom）保留 redirects/app.json。
#>
param(
  [switch]$CheckOnly
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

function Read-JsonFile([string]$path) {
  $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
  return ($raw | ConvertFrom-Json)
}

function Write-JsonFile([string]$path, $obj, [switch]$Compact) {
  if ($Compact) {
    $json = ($obj | ConvertTo-Json -Compress -Depth 8)
  } else {
    $json = ($obj | ConvertTo-Json -Depth 8)
    # PowerShell ConvertTo-Json indents with 2 spaces typically; normalize trailing newline
  }
  [System.IO.File]::WriteAllText(
    $path,
    $json.TrimEnd() + [Environment]::NewLine,
    [System.Text.UTF8Encoding]::new($false)
  )
}

function Get-AppJsonFiles {
  $appRoot = Join-Path $root "APP"
  if (-not (Test-Path -LiteralPath $appRoot)) { return @() }
  return @(
    Get-ChildItem -LiteralPath $appRoot -Directory -Force |
      ForEach-Object {
        $p = Join-Path $_.FullName "app.json"
        if (Test-Path -LiteralPath $p) { $p }
      }
  )
}

function Find-RedirectAppJson([string]$id) {
  $p = Join-Path $root (Join-Path "redirects" (Join-Path $id "app.json"))
  if (Test-Path -LiteralPath $p) { return $p }
  return $null
}

function Sync-HtmlVersions([string]$appDir, [string]$version) {
  $changed = @()
  if (-not (Test-Path -LiteralPath $appDir)) { return $changed }
  $htmls = @(Get-ChildItem -LiteralPath $appDir -Filter "*.html" -File -Force -ErrorAction SilentlyContinue)
  foreach ($f in $htmls) {
    $raw = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    $next = [regex]::Replace($raw, 'v\.\d{6}', "v.$version")
    if ($next -ne $raw) {
      if (-not $CheckOnly) {
        [System.IO.File]::WriteAllText(
          $f.FullName,
          $next.TrimEnd() + [Environment]::NewLine,
          [System.Text.UTF8Encoding]::new($false)
        )
      }
      $changed += $f.FullName
    }
  }
  return $changed
}

function Sync-HtmlFilename([string]$appJsonPath, [string]$version) {
  $appDir = Split-Path -Parent $appJsonPath
  $dated = @(
    Get-ChildItem -LiteralPath $appDir -Filter "*.html" -File -Force -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '^\d{6}_.+\.html$' } |
      Sort-Object Name -Descending
  )
  if (-not $dated.Count) { return $null }
  $cur = $dated[0]
  if ($cur.Name.Substring(0, 6) -eq $version) { return $null }
  $newName = $version + $cur.Name.Substring(6)
  if (Test-Path -LiteralPath (Join-Path $appDir $newName)) { return $null }
  if (-not $CheckOnly) {
    Rename-Item -LiteralPath $cur.FullName -NewName $newName
    $raw = Get-Content -LiteralPath $appJsonPath -Raw -Encoding UTF8
    $next = $raw.Replace($cur.Name, $newName)
    if ($next -ne $raw) {
      [System.IO.File]::WriteAllText($appJsonPath, $next, [System.Text.UTF8Encoding]::new($false))
    }
  }
  return "$($cur.Name) -> $newName"
}

$byId = @{}
$order = New-Object System.Collections.Generic.List[string]
$renames = New-Object System.Collections.Generic.List[string]

# 1) Local APP app.json = source of truth
foreach ($path in (Get-AppJsonFiles)) {
  $meta = Read-JsonFile $path
  if (-not $meta.id) { continue }
  if ($meta.version) {
    $rn = Sync-HtmlFilename $path ([string]$meta.version)
    if ($rn) { [void]$renames.Add("APP/$(Split-Path -Leaf (Split-Path -Parent $path))/$rn") }
  }
  $id = [string]$meta.id
  $byId[$id] = [ordered]@{
    id          = $id
    title       = [string]$meta.title
    description = [string]$meta.description
    version     = [string]$meta.version
    path        = "redirects/$id/"
    _appJson    = $path
    _appDir     = (Split-Path -Parent $path)
  }
  if (-not ($order -contains $id)) { [void]$order.Add($id) }
}

# 2) redirects-only apps (no APP folder)
$redirectsRoot = Join-Path $root "redirects"
if (Test-Path -LiteralPath $redirectsRoot) {
  Get-ChildItem -LiteralPath $redirectsRoot -Directory -Force | ForEach-Object {
    $id = $_.Name
    $aj = Join-Path $_.FullName "app.json"
    if (-not (Test-Path -LiteralPath $aj)) { return }
    if ($byId.ContainsKey($id)) { return }
    $meta = Read-JsonFile $aj
    $byId[$id] = [ordered]@{
      id          = $id
      title       = [string]$meta.title
      description = [string]$meta.description
      version     = [string]$meta.version
      path        = "redirects/$id/"
      _appJson    = $null
      _appDir     = $null
    }
    [void]$order.Add($id)
  }
}

# Prefer hub order from existing catalog if present; keep category/badge extras
$catalogPath = Join-Path $root "catalog.json"
$catalogOrder = @()
$catalogExtras = @{}
if (Test-Path -LiteralPath $catalogPath) {
  $oldCat = @(Read-JsonFile $catalogPath)
  $catalogOrder = @($oldCat | ForEach-Object { [string]$_.id })
  foreach ($o in $oldCat) {
    $oid = [string]$o.id
    if (-not $oid) { continue }
    $ex = @{}
    if ($o.PSObject.Properties.Name -contains 'category' -and $o.category) { $ex.category = [string]$o.category }
    if ($o.PSObject.Properties.Name -contains 'badge' -and $o.badge) { $ex.badge = [string]$o.badge }
    if ($ex.Count -gt 0) { $catalogExtras[$oid] = $ex }
  }
}
$finalOrder = New-Object System.Collections.Generic.List[string]
foreach ($id in $catalogOrder) {
  if ($byId.ContainsKey($id) -and -not ($finalOrder -contains $id)) { [void]$finalOrder.Add($id) }
}
foreach ($id in $order) {
  if ($byId.ContainsKey($id) -and -not ($finalOrder -contains $id)) { [void]$finalOrder.Add($id) }
}

$report = New-Object System.Collections.Generic.List[string]
$dirty = $false
foreach ($r in $renames) {
  $dirty = $true
  [void]$report.Add("rename $r")
}

# Sync redirects/<id>/app.json from APP
foreach ($id in $finalOrder) {
  $m = $byId[$id]
  $redir = Find-RedirectAppJson $id
  if (-not $redir) { continue }
  $want = [ordered]@{
    id          = $m.id
    title       = $m.title
    description = $m.description
    version     = $m.version
    path        = "redirects/$id/"
  }
  if ($catalogExtras.ContainsKey($id)) {
    if ($catalogExtras[$id].ContainsKey('category')) { $want.category = $catalogExtras[$id].category }
    if ($catalogExtras[$id].ContainsKey('badge')) { $want.badge = $catalogExtras[$id].badge }
  } else {
    $cur0 = Read-JsonFile $redir
    if ($cur0.PSObject.Properties.Name -contains 'category' -and $cur0.category) { $want.category = [string]$cur0.category }
    if ($cur0.PSObject.Properties.Name -contains 'badge' -and $cur0.badge) { $want.badge = [string]$cur0.badge }
  }
  $cur = Read-JsonFile $redir
  $same = (
    [string]$cur.id -eq $want.id -and
    [string]$cur.title -eq $want.title -and
    [string]$cur.description -eq $want.description -and
    [string]$cur.version -eq $want.version -and
    [string]$cur.path -eq $want.path -and
    [string]$cur.category -eq [string]$want.category -and
    [string]$cur.badge -eq [string]$want.badge
  )
  if (-not $same) {
    $dirty = $true
    [void]$report.Add("redirects/$id/app.json -> v.$($want.version)")
    if (-not $CheckOnly) { Write-JsonFile $redir ([pscustomobject]$want) -Compact }
  }

  if ($m._appDir) {
    $htmlChanged = Sync-HtmlVersions $m._appDir $m.version
    foreach ($h in $htmlChanged) {
      $dirty = $true
      $rel = $h.Substring($root.Length).TrimStart('\', '/')
      [void]$report.Add("$rel -> v.$($m.version)")
    }
  }
}

# Rebuild catalog.json
$catalogItems = @()
foreach ($id in $finalOrder) {
  $m = $byId[$id]
  $row = [ordered]@{
    id          = $m.id
    title       = $m.title
    description = $m.description
    version     = $m.version
    path        = "redirects/$id/"
  }
  if ($catalogExtras.ContainsKey($id)) {
    if ($catalogExtras[$id].ContainsKey('category')) { $row.category = $catalogExtras[$id].category }
    if ($catalogExtras[$id].ContainsKey('badge')) { $row.badge = $catalogExtras[$id].badge }
  }
  $catalogItems += [pscustomobject]$row
}

$catalogChanged = $true
if (Test-Path -LiteralPath $catalogPath) {
  try {
    $old = @(Read-JsonFile $catalogPath)
    if ($old.Count -eq $catalogItems.Count) {
      $catalogChanged = $false
      for ($i = 0; $i -lt $old.Count; $i++) {
        if (
          [string]$old[$i].id -ne $catalogItems[$i].id -or
          [string]$old[$i].title -ne $catalogItems[$i].title -or
          [string]$old[$i].description -ne $catalogItems[$i].description -or
          [string]$old[$i].version -ne $catalogItems[$i].version -or
          [string]$old[$i].path -ne $catalogItems[$i].path -or
          [string]$old[$i].category -ne [string]$catalogItems[$i].category -or
          [string]$old[$i].badge -ne [string]$catalogItems[$i].badge
        ) { $catalogChanged = $true; break }
      }
    }
  } catch { $catalogChanged = $true }
}

if ($catalogChanged) {
  $dirty = $true
  [void]$report.Add("catalog.json synced ($($catalogItems.Count) apps)")
  if (-not $CheckOnly) {
    # Pretty array, one object per line-ish via ConvertTo-Json
    Write-JsonFile $catalogPath $catalogItems
  }
}

if ($CheckOnly) {
  if ($dirty) {
    Write-Output "DRIFT"
    $report | ForEach-Object { Write-Output $_ }
    exit 2
  }
  Write-Output "OK"
  exit 0
}

if (-not $dirty) {
  Write-Output "SYNC_OK|no changes"
} else {
  Write-Output ("SYNC_OK|" + ($report -join "; "))
  $report | ForEach-Object { Write-Output ("  - " + $_) }
}
exit 0
