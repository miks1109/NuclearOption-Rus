# Русификатор Nuclear Option 0.35.x — установщик
# Копирует files/* в <игра>\BepInEx\plugins\LocalizationPatch\
# Никаких записей вне папки игры, никакого сетевого доступа.
$ErrorActionPreference = 'Stop'
Write-Host '=== Русификатор Nuclear Option 0.35.x (community, неофициальный) ===' -ForegroundColor Cyan

$gameDir = $null
$libs = @()
$steamPath = $null
try {
    $steamPath = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction Stop).SteamPath
} catch { }
if ($steamPath) {
    $steamPath = $steamPath -replace '/', '\'
    $libs += $steamPath
    $vdf = Join-Path $steamPath 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        foreach ($line in Get-Content -LiteralPath $vdf) {
            if ($line -match '"path"\s+"([^"]+)"') {
                $libs += ($Matches[1] -replace '\\\\', '\')
            }
        }
    }
}
foreach ($lib in ($libs | Select-Object -Unique)) {
    $cand = Join-Path $lib 'steamapps\common\Nuclear Option'
    if (Test-Path -LiteralPath (Join-Path $cand 'NuclearOption.exe')) { $gameDir = $cand; break }
}
if ($gameDir) {
    Write-Host "Игра найдена через Steam: $gameDir"
} else {
    Write-Host 'Игра через Steam не найдена. Введите путь к папке игры (рядом с NuclearOption.exe).'
    $manual = Read-Host 'Путь к папке игры'
    $manual = $manual.Trim().Trim('"')
    if (-not $manual -or -not (Test-Path -LiteralPath $manual)) {
        Write-Host "ОШИБКА: папка не существует: [$manual]" -ForegroundColor Red
        Read-Host 'Нажмите Enter для выхода'
        exit 1
    }
    $gameDir = $manual
}

# winhttp.dll лежит в КОРНЕ игры рядом с NuclearOption.exe, а не внутри BepInEx\
$winhttp = Join-Path $gameDir 'winhttp.dll'
if (-not (Test-Path -LiteralPath $winhttp)) {
    Write-Host 'ОШИБКА: BepInEx не установлен (не найден winhttp.dll рядом с NuclearOption.exe).' -ForegroundColor Red
    Write-Host 'Скачайте BepInEx 5.4.x (x64): https://github.com/BepInEx/BepInEx/releases'
    Write-Host 'Распакуйте СОДЕРЖИМОЕ архива в корень игры (winhttp.dll и папка BepInEx — рядом с NuclearOption.exe),'
    Write-Host 'запустите игру один раз, затем повторите установку.'
    Read-Host 'Нажмите Enter для выхода'
    exit 1
}

$pluginDir = Join-Path $gameDir 'BepInEx\plugins\LocalizationPatch'
New-Item -ItemType Directory -Force -Path $pluginDir | Out-Null

$existing = Join-Path $pluginDir 'ru.json'
if (Test-Path -LiteralPath $existing) {
    Copy-Item -LiteralPath $existing -Destination (Join-Path $pluginDir 'ru.json.bak') -Force
    Write-Host 'Существующий ru.json сохранён как ru.json.bak'
}

$filesDir = Join-Path $PSScriptRoot 'files'
Copy-Item -Path (Join-Path $filesDir '*') -Destination $pluginDir -Force
Write-Host "Скопировано в: $pluginDir" -ForegroundColor Green
Get-ChildItem -LiteralPath $filesDir | ForEach-Object { Write-Host "  $($_.Name)" }

Write-Host ''
Write-Host 'Готово. Запустите игру. Если игра уже запущена — нажмите Ctrl+F10 для перезагрузки словаря.' -ForegroundColor Cyan
Write-Host 'Хоткеи: Ctrl+F10 — перезагрузка словаря, F10 — панель, Ctrl+F11 — дамп непереведённых строк.'
Read-Host 'Нажмите Enter для выхода'
