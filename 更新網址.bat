@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"

echo.
echo === Innerpage_SaaS 快速更新轉發網址 ===
echo.
echo 說明：轉發入口在 redirects\^<app^>\
echo       APP\ 本機實體檔不進 git、也不會被這支工具推送。
echo.

if not exist "scripts\update-redirect-url.ps1" (
  echo [錯誤] 找不到 scripts\update-redirect-url.ps1
  goto :END_FAIL
)
if not exist "redirects\" (
  echo [錯誤] 找不到 redirects\ 資料夾
  goto :END_FAIL
)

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

if "!APP!"=="" (
  echo 可選應用：
  for /l %%I in (1,1,!APP_COUNT!) do echo   %%I^) !APP_%%I!
  echo.
  set /p "CHOICE=選編號或輸入資料夾名: "
  if "!CHOICE!"=="" goto :END_OK
  for /f "tokens=* delims= " %%C in ("!CHOICE!") do set "CHOICE=%%C"
  if "!CHOICE!"=="" goto :END_OK
  set "APP="
  for /l %%I in (1,1,!APP_COUNT!) do (
    if /i "!CHOICE!"=="%%I" set "APP=!APP_%%I!"
    if /i "!CHOICE!"=="!APP_%%I!" set "APP=!APP_%%I!"
  )
  if "!APP!"=="" (
    echo [錯誤] 無效選擇：!CHOICE!
    goto :END_FAIL
  )
)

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

if "!NEWURL!"=="" set /p "NEWURL=新網址 (https://...): "
if "!NEWURL!"=="" goto :END_OK

set "RESULT="
for /f "usebackq delims=" %%R in (`powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\update-redirect-url.ps1" -App "!APP!" -Url "!NEWURL!"`) do set "RESULT=%%R"
if errorlevel 1 (
  echo [錯誤] 寫入失敗
  goto :END_FAIL
)

if /i "!RESULT:~0,9!"=="UNCHANGED" (
  echo 網址沒變，不推送。
  goto :END_OK
)

echo !RESULT!
echo.

if not exist ".git" (
  echo [錯誤] 這裡不是 git repo。網址已寫入本機，但無法 push。
  echo 請先在此資料夾接上 origin 後再跑，或手動 push。
  goto :END_FAIL
)

echo 準備 commit + push（不會加入 APP\）...
git pull --ff-only origin main
if errorlevel 1 echo [警告] pull 失敗，仍嘗試繼續...

git add "redirects\!APP!\redirect.config.js"
git -c user.name="YijiaMango" -c user.email="yijiacccsss@gmail.com" commit -m "Update redirects/!APP! URL."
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
echo 完成。Pages：https://yijiamango.github.io/Innerpage_SaaS/redirects/!APP!/
goto :END_OK

:END_FAIL
echo.
pause
exit /b 1

:END_OK
echo.
pause
exit /b 0
