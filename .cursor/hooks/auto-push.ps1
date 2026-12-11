$ErrorActionPreference = "Continue"
[void][Console]::In.ReadToEnd()
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location -LiteralPath $root

if (-not (Test-Path ".git")) { Write-Output "{}"; exit 0 }

$changed = @(git status --porcelain -- hub.css hub.js)
if ($changed.Count) {
  $v = Get-Date -Format "yyMMddHHmm"
  $p = Join-Path $root "index.html"
  $c = [IO.File]::ReadAllText($p)
  $c = $c -replace 'hub\.css(\?v=\d+)?"', "hub.css?v=$v`"" -replace 'hub\.js(\?v=\d+)?"', "hub.js?v=$v`""
  [IO.File]::WriteAllText($p, $c, [Text.UTF8Encoding]::new($false))
}

git add -u 2>$null
git add -- catalog.json redirects scripts hub.css hub.js index.html "*.bat" .cursor 2>$null
git diff --cached --quiet
if ($LASTEXITCODE -eq 0) { Write-Output "{}"; exit 0 }

git -c user.name="YijiaMango" -c user.email="yijiacccsss@gmail.com" commit -q -m "Auto sync from Cursor agent." 2>$null
git pull -q --rebase origin main 2>$null
git push -q origin main 2>$null
Write-Output "{}"
exit 0
