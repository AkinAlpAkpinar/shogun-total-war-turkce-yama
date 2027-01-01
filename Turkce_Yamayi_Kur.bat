@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

echo ============================================================
echo   Total War: Shogun 1 Gold - Turkce Yama Kurulumu
echo ============================================================
echo.

where node >nul 2>&1
if errorlevel 1 (
    echo [HATA] Bilgisayarda Node.js bulunamadi.
    echo Bu yama telif haklarina uymak icin oyun dosyasi icermez;
    echo kendi oyun dosyalarinizi yerel olarak yamalamak icin Node.js gerekir.
    echo.
    echo Indirme adresi: https://nodejs.org ^(LTS surumu onerilir^)
    echo Kurulumdan sonra bu betigi tekrar calistirin.
    pause
    exit /b 1
)

set "REPO_DIR=%~dp0"
set "GAME_DIR="

if exist "%REPO_DIR%ShogunM.exe" set "GAME_DIR=%REPO_DIR:~0,-1%"
if not defined GAME_DIR if exist "%REPO_DIR%..\ShogunM.exe" set "GAME_DIR=%REPO_DIR%.."
if not defined GAME_DIR if exist "C:\Program Files\GOG Galaxy\Games\Total War Shogun 1 Gold\ShogunM.exe" set "GAME_DIR=C:\Program Files\GOG Galaxy\Games\Total War Shogun 1 Gold"
if not defined GAME_DIR if exist "C:\Program Files (x86)\GOG Galaxy\Games\Total War Shogun 1 Gold\ShogunM.exe" set "GAME_DIR=C:\Program Files (x86)\GOG Galaxy\Games\Total War Shogun 1 Gold"
if not defined GAME_DIR if exist "C:\GOG Games\Total War Shogun 1 Gold\ShogunM.exe" set "GAME_DIR=C:\GOG Games\Total War Shogun 1 Gold"
if not defined GAME_DIR if exist "C:\Program Files (x86)\Steam\steamapps\common\Total War SHOGUN\ShogunM.exe" set "GAME_DIR=C:\Program Files (x86)\Steam\steamapps\common\Total War SHOGUN"

if defined GAME_DIR (
    echo Oyun klasoru bulundu:
    echo   "!GAME_DIR!"
    echo.
    set /p "CONFIRM=Bu klasore kurulsun mu? (E/H, varsayilan E): "
    if /i "!CONFIRM!"=="H" set "GAME_DIR="
)

:ask_dir
if not defined GAME_DIR (
    echo.
    echo Lutfen oyunun kurulu oldugu klasoru ^(ShogunM.exe'nin oldugu yer^)
    echo yapistirin veya bu pencereye surukleyip birakin, ardindan Enter'a basin:
    set /p "USER_DIR=Klasor yolu: "
    set "USER_DIR=!USER_DIR:"=!"
    if "!USER_DIR:~-1!"=="\" set "USER_DIR=!USER_DIR:~0,-1!"
    if exist "!USER_DIR!\ShogunM.exe" (
        set "GAME_DIR=!USER_DIR!"
    ) else (
        echo [HATA] "!USER_DIR!" icinde ShogunM.exe bulunamadi. Tekrar deneyin.
        goto ask_dir
    )
)

echo.
echo [1/3] MonoFont dosyalarina Turkce karakterler ekleniyor...
node "%REPO_DIR%scripts\patch_fonts.js" --game-dir "!GAME_DIR!"
if errorlevel 1 (
    echo.
    echo [HATA] Font yamalama basarisiz oldu.
    echo Oyun Program Files altindaysa bu dosyaya sag tiklayip "Yonetici olarak calistir" secin.
    pause
    exit /b 1
)

echo.
echo [2/3] Turkce metin yamasi uygulaniyor ^(Windows-1254^)...
node "%REPO_DIR%scripts\apply_patch.js" --game-dir "!GAME_DIR!"
if errorlevel 1 (
    echo.
    echo [HATA] Metin yamalama basarisiz oldu.
    echo Oyun Program Files altindaysa "Yonetici olarak calistir" secin.
    pause
    exit /b 1
)

echo.
echo [3/3] Yamalanan dosyalar dogrulaniyor...
node "%REPO_DIR%scripts\validate.js" --game-dir "!GAME_DIR!"
if errorlevel 1 (
    echo.
    echo [UYARI] Dogrulama sirasinda hata tespit edildi.
    pause
    exit /b 1
)

echo.
echo ============================================================
echo   [BASARILI] Turkce yama kuruldu ve dogrulandi!
echo   Orijinal yedekler: "!GAME_DIR!\TurkishMod_Backup"
echo   Oyunu baslatip Turkce olarak oynayabilirsiniz.
echo ============================================================
echo.
pause
