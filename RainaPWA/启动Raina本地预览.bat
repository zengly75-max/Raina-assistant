@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo ===================================================
echo   Raina AI 助理 - 本地预览服务（零依赖）
echo ===================================================
echo.
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /i "IPv4"') do (
  echo   手机和电脑连同一 Wi-Fi，在 iPhone Safari 打开：
  echo   http://%%a:8088
)
echo.
echo   电脑本机可直接打开：http://localhost:8088
echo   关闭本窗口即可停止服务
echo ===================================================
echo.
where python >nul 2>nul
if %errorlevel%==0 (
  python -m http.server 8088 --bind 0.0.0.0
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -Command ^
    "$root = (Get-Location).Path; $listener = New-Object System.Net.HttpListener; $listener.Prefixes.Add('http://localhost:8088/'); $listener.Start(); Write-Host '已启动本机预览：http://localhost:8088'; Start-Process 'http://localhost:8088'; while ($listener.IsListening) { $ctx = $listener.GetContext(); $rel = $ctx.Request.Url.AbsolutePath.TrimStart('/'); if ([string]::IsNullOrEmpty($rel)) { $rel = 'index.html' }; $file = Join-Path $root $rel; if (Test-Path $file -PathType Leaf) { $bytes = [System.IO.File]::ReadAllBytes($file); $ext = [System.IO.Path]::GetExtension($file).ToLower(); $mime = switch ($ext) { '.html' {'text/html; charset=utf-8'} '.css' {'text/css; charset=utf-8'} '.js' {'application/javascript; charset=utf-8'} '.json' {'application/json; charset=utf-8'} '.png' {'image/png'} default {'application/octet-stream'} }; $ctx.Response.ContentType = $mime; $ctx.Response.ContentLength64 = $bytes.Length; $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length) } else { $ctx.Response.StatusCode = 404 }; $ctx.Response.Close() }"
)
pause
