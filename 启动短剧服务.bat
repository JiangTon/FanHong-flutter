@echo off
chcp 65001 >nul
title 番红 · 短剧服务 (hongguo-web)

set "SERVER_DIR=D:\project\Fanqie\hongguo-web\server"
set PORT=8787

echo ============================================
echo   番红 · 短剧服务 (hongguo-web)
echo ============================================
echo.

if not exist "%SERVER_DIR%" (
  echo [错误] 找不到 hongguo-web 项目：
  echo   %SERVER_DIR%
  echo.
  echo 请先把它放在 D:\project\Fanqie\hongguo-web
  pause
  exit /b 1
)

cd /d "%SERVER_DIR%"

if not exist "node_modules" (
  echo 首次运行，正在安装依赖...
  call npm install --no-audit --no-fund
  echo.
)

echo 正在启动短剧服务，端口 %PORT% ...
echo 启动后保持此窗口打开，然后打开番红客户端的「短剧」页。
echo 关闭此窗口即停止短剧服务。
echo.

node index.mjs
pause
