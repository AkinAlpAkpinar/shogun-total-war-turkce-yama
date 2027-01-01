@echo off
chcp 65001 >nul
setlocal

echo ============================================================
echo   Total War: Shogun 1 Gold - Orijinal Ingilizceye Donus
echo ============================================================
echo.

net session >nul 2>&1
if errorlevel 1 (
    echo Yonetici izni isteniyor...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0scripts\Patcher.ps1" -Mode restore
if errorlevel 1 (
    echo.
    echo [HATA] Geri yukleme sirasinda bir hata olustu.
    echo.
    pause
    exit /b 1
)

echo.
echo ============================================================
echo   [BASARILI] Orijinal Ingilizce dosyalar geri yuklendi!
echo ============================================================
echo.
pause
