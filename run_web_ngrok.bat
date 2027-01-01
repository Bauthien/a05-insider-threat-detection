@echo off
chcp 65001 >nul
title DataWatch - Khoi dong Web & Chia se link ngrok
color 0B

set "PROJECT_DIR=%~dp0datawatch_project"

echo ====================================================================
echo   DATAWATCH - KHOI DONG SERVER WEB & MO LINK CONG KHAI (NGROK)
echo ====================================================================
echo.

where ngrok >nul 2>&1
if errorlevel 1 (
    echo [LOI] Khong tim thay lenh "ngrok" tren may!
    echo Hay cai ngrok bang: winget install ngrok.ngrok
    echo Sau do chay: ngrok config add-authtoken ^<TOKEN_CUA_BAN^>
    pause
    exit /b 1
)

:: 1. Khoi dong Django Web Server o cong 8000 (neu chua chay)
netstat -ano | findstr ":8000 " | findstr "LISTENING" >nul 2>&1
if errorlevel 1 (
    echo [1/3] Dang khoi dong Django Web Server tai cong 8000...
    start "DataWatch Django Server (Port 8000)" /D "%PROJECT_DIR%" cmd /k python manage.py runserver 0.0.0.0:8000
    timeout /t 3 /nobreak >nul
) else (
    echo [1/3] Django Server da dang chay san o cong 8000.
)

:: 2. Mo duong ham ngrok tro vao cong 8000 (neu chua chay)
netstat -ano | findstr ":4040 " | findstr "LISTENING" >nul 2>&1
if errorlevel 1 (
    echo [2/3] Dang mo duong ham ngrok ra Internet (cong 8000)...
    start "DataWatch ngrok Tunnel" cmd /k ngrok http 8000
) else (
    echo [2/3] ngrok da dang chay san o cong 4040.
)

:: 3. Cho ngrok tao link cong khai va tu dong sao chep vao Clipboard
echo [3/3] Dang lay link cong khai tu ngrok...
echo.
powershell -NoProfile -Command "$url = $null; for ($i = 0; $i -lt 25; $i++) { Start-Sleep -Milliseconds 800; try { $resp = Invoke-RestMethod -Uri 'http://127.0.0.1:4040/api/tunnels' -TimeoutSec 2; $t = $resp.tunnels | Where-Object { $_.public_url -like 'https://*' } | Select-Object -First 1; if ($t) { $url = $t.public_url; break } } catch {} }; if ($url) { $loginUrl = $url + '/login'; Set-Clipboard -Value $loginUrl; Write-Host '====================================================================' -ForegroundColor Green; Write-Host '  THANH CONG! LINK CHIA SE CHO MOI NGUOI (DA TU DONG COPY):' -ForegroundColor Green; Write-Host ('  ' + $loginUrl) -ForegroundColor Yellow; Write-Host '====================================================================' -ForegroundColor Green; Write-Host ''; Write-Host '  - Chi can nhan Ctrl+V de gui link qua Zalo / Messenger / Teams.' -ForegroundColor Cyan; Write-Host '  - Lan dau mo link, nguoi xem bam nut Visit Site cua ngrok la vao web.' -ForegroundColor Gray; Write-Host '  - Giu 2 cua so Django va ngrok mo trong suot thoi gian chia se.' -ForegroundColor Gray; Start-Process $loginUrl } else { Write-Host '[CANH BAO] Chua lay duoc link tu dong. Hay xem dong Forwarding trong cua so ngrok.' -ForegroundColor Yellow }"

echo.
pause
