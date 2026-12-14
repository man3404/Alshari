@echo off
for /f %%i in ('powershell -NoProfile -Command "[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()"') do set BN=%%i
call flutter build web --release --pwa-strategy=none --build-number=%BN%
copy /Y flutter_service_worker.js build\web\flutter_service_worker.js
echo.
echo Done. Build number: %BN%
