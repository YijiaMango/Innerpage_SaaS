@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"

echo.
echo === Innerpage_SaaS：同步版本 + 更新轉發網址 ===
echo.

if not exist "scripts\update-redirect-url.ps1" (
  echo [錯誤] 找不到 scripts\update-redirect-url.ps1
  goto :END_FAIL
)
if not exist "scripts\sync-app-meta.ps1" (
  echo [錯誤] 找不到 scripts\sync-app-meta.ps1
  goto :END_FAIL
)
if not exist "redirects\" (
  echo [錯誤] 找不到 redirects\ 資料夾
  goto :END_FAIL
)

REM ---- 一律先同步：APP/app.json → catalog + redirects/app.json + HTML v.YYMMDD ----
echo [1/2] 同步版本／catalog／HTML...
set "SYNC_LINE="
for /f "usebackq delims=" %%R in (`powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\sync-app-meta.ps1"`) do (
  if not defined SYNC_LINE set "SYNC_LINE=%%R"
  echo   %%R
)
if errorlevel 1 (
  echo [錯誤] 同步失敗
  goto :END_FAIL
)
echo.

set "APP_COUNT=0"
for /f "usebackq delims=" %%A in (`powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\update-redirect-url.ps1" -List`) do (
  set /a APP_COUNT+=1
  set "APP_!APP_COUNT!=%%A"
)

if "!APP_COUNT!"=="0" (
  echo [錯誤] redirects\ 底下找不到任何 redirect.config.js
  goto :END_FAIL
)

set "APP=%~1"
set "NEWURL=%~2"
set "MODE=%~1"

REM 只同步：更新網址.bat sync
if /i "!MODE!"=="sync" (
  echo 僅同步，不改轉發網址。
  goto :COMMIT_SYNC
)
if /i "!MODE!"=="--sync" (
  echo 僅同步，不改轉發網址。
  goto :COMMIT_SYNC
)

if not "!APP!"=="" goto :HAVE_APP
echo [2/2] 更新轉發網址，直接 Enter 跳過
echo 可選應用：
for /l %%I in (1,1,!APP_COUNT!) do echo   %%I^) !APP_%%I!
echo.
set "CHOICE="
set /p "CHOICE=選編號或資料夾名，空白=只同步: "
if "!CHOICE!"=="" goto :COMMIT_SYNC
for /f "tokens=* delims= " %%C in ("!CHOICE!") do set "CHOICE=%%C"
for /l %%T in (1,1,8) do if "!CHOICE:~-1!"==" " set "CHOICE=!CHOICE:~0,-1!"
if "!CHOICE!"=="" goto :COMMIT_SYNC
set "APP="
for /l %%I in (1,1,!APP_COUNT!) do if /i "!CHOICE!"=="%%I" set "APP=!APP_%%I!"
for /l %%I in (1,1,!APP_COUNT!) do if /i "!CHOICE!"=="!APP_%%I!" set "APP=!APP_%%I!"
if not "!APP!"=="" goto :HAVE_APP
echo [錯誤] 無效選擇：!CHOICE!
goto :END_FAIL

:HAVE_APP
if /i "!APP:~0,10!"=="redirects\" set "APP=!APP:~10!"
if /i "!APP:~0,10!"=="redirects/" set "APP=!APP:~10!"

if /i "!APP!"=="APP" (
  echo [錯誤] APP\ 是本機實體目錄，不作為轉發入口。
  goto :END_FAIL
)

if not exist "redirects\!APP!\redirect.config.js" (
  echo [錯誤] 找不到 redirects\!APP!\redirect.config.js
  goto :END_FAIL
)

set "OLDURL="
for /f "usebackq delims=" %%U in (`powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\update-redirect-url.ps1" -App "!APP!" -ReadOnly`) do set "OLDURL=%%U"

echo.
echo 應用：redirects\!APP!
echo 目前：!OLDURL!
echo.

if "!NEWURL!"=="" set /p "NEWURL=新網址 (https://...，空白=跳過): "
if "!NEWURL!"=="" goto :COMMIT_SYNC

set "RESULT="
for /f "usebackq delims=" %%R in (`powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\update-redirect-url.ps1" -App "!APP!" -Url "!NEWURL!" 2^>^&1`) do set "RESULT=%%R"
if /i "!RESULT:~0,8!"=="UPDATED|" goto :URL_OK
if /i "!RESULT:~0,10!"=="UNCHANGED|" goto :URL_OK
echo [錯誤] 寫入失敗：!RESULT!
goto :END_FAIL
:URL_OK

if /i "!RESULT:~0,9!"=="UNCHANGED" (
  echo 網址沒變。
  goto :COMMIT_SYNC
)

echo !RESULT!
echo.

:COMMIT_SYNC
if not exist ".git" (
  echo [提示] 非 git repo：本機已同步／寫入，略過 commit／push。
  goto :END_OK
)

echo 準備 commit + push（含 catalog／app.json／HTML 版本）...
git pull --ff-only origin main
if errorlevel 1 echo [警告] pull 失敗，仍嘗試繼續...

git add "catalog.json" "APP" "redirects" "hub.css" "hub.js" "index.html" "scripts" 2>nul
git add -u "catalog.json" "APP" "redirects" 2>nul

git diff --cached --quiet
if errorlevel 1 (
  git -c user.name="YijiaMango" -c user.email="yijiacccsss@gmail.com" commit -m "Sync app versions / redirect URLs."
  if errorlevel 1 (
    echo [錯誤] commit 失敗
    goto :END_FAIL
  )
  git push origin main
  if errorlevel 1 (
    echo [錯誤] push 失敗
    goto :END_FAIL
  )
  echo.
  echo 完成。Pages：https://yijiamango.github.io/Innerpage_SaaS/
) else (
  echo 沒有需要提交的變更。
)

goto :END_OK

:END_FAIL
echo.
timeout /t 3 /nobreak >nul
exit /b 1

:END_OK
echo.
timeout /t 1 /nobreak >nul
exit /b 0
