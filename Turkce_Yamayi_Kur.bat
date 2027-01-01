@echo off
chcp 65001 >nul
setlocal

echo ============================================================
echo   Total War: Shogun 1 Gold - Tek Tikla Turkce Yama Kurulumu
echo ============================================================
echo.

REM Program Files altina yazabilmek icin gerekiyorsa otomatik yonetici izni iste
net session >nul 2>&1
if errorlevel 1 (
    echo Yonetici izni isteniyor...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0scripts\Patcher.ps1" -Mode install
if errorlevel 1 (
    echo.
    echo [HATA] Kurulum sirasinda bir hata olustu.
    echo.
    pause
    exit /b 1
)

echo.
echo ============================================================
echo   [BASARILI] Turkce yama kuruldu ve dogrulandi!
echo   Oyunu baslatip Turkce olarak oynayabilirsiniz.
echo ============================================================
echo.
pause
