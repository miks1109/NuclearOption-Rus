# merge-patch.ps1 — слияние патча перевода в ru.json (инструмент контрибьюторов).
# Использование:
#   powershell -ExecutionPolicy Bypass -File merge-patch.ps1 -Dir "<игра>\BepInEx\plugins\LocalizationPatch" -PatchFile my-patch.json
# Патч — плоский JSON-объект {"Exact English string": "Перевод", ...}.
# Существующие ключи перезаписываются, новые добавляются. Бэкап: ru.json.bak. Запись: UTF-8 без BOM.
param(
    [Parameter(Mandatory = $true)][string]$Dir,
    [Parameter(Mandatory = $true)][string]$PatchFile
)
$ErrorActionPreference = 'Stop'

$rxStr = [regex]'"(?:[^"\\\u0000-\u001F]|\\["\\/bfnrt]|\\u[0-9a-fA-F]{4})*"'
$unescape = [System.Text.RegularExpressions.MatchEvaluator]{
    param($m)
    $t = $m.Value.Substring(1)
    switch ($t[0]) {
        '"' { '"' } '\' { '\' } '/' { '/' }
        'b' { [string][char]8 } 'f' { [string][char]12 }
        'n' { [string][char]10 } 'r' { [string][char]13 } 't' { [string][char]9 }
        'u' { [string][char][Convert]::ToInt32($t.Substring(1), 16) }
    }
}
function Read-FlatJson([string]$path) {
    # Строгий разбор плоского объекта {string: string, ...}; ключи чувствительны к регистру.
    $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
    $ms = $rxStr.Matches($text)
    if ($ms.Count -eq 0) {
        if ($text.Trim() -ne '{}') { throw "Не JSON-объект: $path" }
        return ,(New-Object 'System.Collections.Generic.List[object]')
    }
    if ($ms.Count % 2 -ne 0) { throw "Нечётное число строковых токенов (ожидается плоский объект строка:строка): $path" }
    if ($text.Substring(0, $ms[0].Index) -notmatch '^\s*\{\s*$') { throw "Неожиданное содержимое перед первым ключом: $path" }
    for ($i = 0; $i -lt $ms.Count - 1; $i++) {
        $gap = $text.Substring($ms[$i].Index + $ms[$i].Length, $ms[$i+1].Index - ($ms[$i].Index + $ms[$i].Length))
        $ok = if ($i % 2 -eq 0) { $gap -match '^\s*:\s*$' } else { $gap -match '^\s*,\s*$' }
        if (-not $ok) { throw "Структурная ошибка JSON возле смещения $($ms[$i].Index + $ms[$i].Length): $path" }
    }
    $last = $ms[$ms.Count - 1]
    if ($text.Substring($last.Index + $last.Length) -notmatch '^\s*\}\s*$') { throw "Неожиданное содержимое после последнего значения: $path" }
    $pairs = New-Object 'System.Collections.Generic.List[object]'
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    for ($i = 0; $i -lt $ms.Count; $i += 2) {
        $k = [regex]::Replace($ms[$i].Value.Substring(1, $ms[$i].Value.Length - 2), '\\(u[0-9a-fA-F]{4}|["\\/bfnrt])', $unescape)
        $v = [regex]::Replace($ms[$i+1].Value.Substring(1, $ms[$i+1].Value.Length - 2), '\\(u[0-9a-fA-F]{4}|["\\/bfnrt])', $unescape)
        if (-not $seen.Add($k)) { throw "Дубликат ключа (регистрозависимо): [$k] в $path" }
        $pairs.Add(@($k, $v))
    }
    return ,$pairs
}

$escapeEval = [System.Text.RegularExpressions.MatchEvaluator]{
    param($m)
    $c = $m.Value[0]
    switch ($c) {
        '"'  { '\"' }
        '\'  { '\\' }
        "`n" { '\n' }
        "`r" { '\r' }
        "`t" { '\t' }
        "`b" { '\b' }
        "`f" { '\f' }
        default { '\u{0:x4}' -f [int]$c }
    }
}
function Escape-JsonString([string]$s) {
    return [regex]::Replace($s, '["\\\u0000-\u001F\u0027<>&]', $escapeEval)
}

$ruPath = Join-Path $Dir 'ru.json'
if (-not (Test-Path -LiteralPath $ruPath)) { throw "Не найден ru.json в [$Dir]" }
if (-not (Test-Path -LiteralPath $PatchFile)) { throw "Не найден файл патча [$PatchFile]" }

$base = Read-FlatJson $ruPath
$patch = Read-FlatJson $PatchFile

Copy-Item -LiteralPath $ruPath -Destination (Join-Path $Dir 'ru.json.bak') -Force

$index = New-Object 'System.Collections.Generic.Dictionary[string,int]' ([StringComparer]::Ordinal)
for ($i = 0; $i -lt $base.Count; $i++) { $index[$base[$i][0]] = $i }
$added = 0; $overwritten = 0
foreach ($p in $patch) {
    $k = $p[0]; $v = $p[1]
    $found = 0
    if ($index.TryGetValue($k, [ref]$found)) {
        if ($base[$found][1] -cne $v) { $overwritten++ }
        $base[$found] = @($k, $v)
    } else {
        $base.Add(@($k, $v))
        $index[$k] = $base.Count - 1
        $added++
    }
}

$sb = New-Object Text.StringBuilder
[void]$sb.Append('{')
for ($i = 0; $i -lt $base.Count; $i++) {
    if ($i -gt 0) { [void]$sb.Append(',') }
    [void]$sb.Append('"').Append((Escape-JsonString $base[$i][0])).Append('":"').Append((Escape-JsonString $base[$i][1])).Append('"')
}
[void]$sb.Append('}')
[IO.File]::WriteAllText($ruPath, $sb.ToString(), (New-Object Text.UTF8Encoding($false)))

Write-Output "Добавлено: $added"
Write-Output "Перезаписано: $overwritten"
Write-Output "Всего: $($base.Count)"
Write-Output "Бэкап: $(Join-Path $Dir 'ru.json.bak')"
Write-Output 'Запись: UTF-8 без BOM. Нажмите Ctrl+F10 в игре для перезагрузки словаря.'
