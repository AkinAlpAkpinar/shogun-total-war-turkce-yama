@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

echo ============================================================
echo   Total War: Shogun 1 Gold - Orijinal Ingilizceye Donus
echo ============================================================
echo.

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
    set /p "CONFIRM=Bu klasorde orijinal Ingilizce dosyalara donulsun mu? (E/H, varsayilan E): "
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

set "BACKUP_DIR=!GAME_DIR!\TurkishMod_Backup"
if not exist "!BACKUP_DIR!\Loc\Eng\Frontend.txt" (
    echo [HATA] Yedek klasoru bulunamadi: "!BACKUP_DIR!"
    pause
    exit /b 1
)

echo.
echo [1/2] Orijinal Ingilizce metin dosyalari geri yukleniyor...
xcopy /Y /Q "!BACKUP_DIR!\Loc\Eng\*" "!GAME_DIR!\Loc\Eng\" >nul
if errorlevel 1 (
    echo [HATA] Loc\Eng geri yuklenemedi. "Yonetici olarak calistir" ile tekrar deneyin.
    pause
    exit /b 1
)

echo [2/2] Orijinal font dosyalari geri yukleniyor...
xcopy /Y /Q "!BACKUP_DIR!\MonoFont\*.bp8" "!GAME_DIR!\MonoFont\" >nul
if errorlevel 1 (
    echo [HATA] MonoFont geri yuklenemedi. "Yonetici olarak calistir" ile tekrar deneyin.
    pause
    exit /b 1
)

> "!GAME_DIR!\lang.cfg" echo 0

echo.
echo [BASARILI] Orijinal Ingilizce dosyalar geri yuklendi!
echo.
pause
