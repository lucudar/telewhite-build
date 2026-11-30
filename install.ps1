# Telewhite: установка или обновление через установщик последней сборки.
# Запуск в PowerShell:
#   irm https://raw.githubusercontent.com/lucudar/telewhite-build/main/install.ps1 | iex
# Бета-сборки (ещё не в dev):
#   $env:TELEWHITE_CHANNEL = 'beta'; irm https://raw.githubusercontent.com/lucudar/telewhite-build/main/install.ps1 | iex
#
# Скрипт скачивает Telewhite-setup-x64.exe из релиза, сверяет его SHA-256 с
# SHA256SUMS.txt того же релиза и ставит тихо: для текущего пользователя, без
# прав администратора, в %LOCALAPPDATA%\Programs\Telewhite (чаты остаются).
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$headers = @{ 'User-Agent' = 'Telewhite-Installer' }
$setupName = 'Telewhite-setup-x64.exe'
$beta = ($env:TELEWHITE_CHANNEL -eq 'beta')

function Get-Asset($release, $name) {
    $release.assets | Where-Object { $_.name -eq $name } | Select-Object -First 1
}

Write-Host 'Telewhite: ищу последнюю сборку...'
# Windows PowerShell returns the JSON array as one object: keep it in a
# variable first, piping the variable enumerates the releases.
$all = Invoke-RestMethod -Uri 'https://api.github.com/repos/lucudar/telewhite-build/releases?per_page=30' -Headers $headers
$releases = @($all | Where-Object { -not $_.draft -and (Get-Asset $_ $setupName) -and (Get-Asset $_ 'SHA256SUMS.txt') })
$release = $releases | Where-Object { $beta -or -not $_.prerelease } | Select-Object -First 1
if (-not $release) {
    $release = $releases | Select-Object -First 1
    if ($release) {
        Write-Host 'Стабильной сборки с установщиком ещё нет, ставлю бета-сборку.' -ForegroundColor Yellow
    }
}
if (-not $release) { throw 'В релизах нет сборки с установщиком.' }

$setup = Get-Asset $release $setupName
$sums = Get-Asset $release 'SHA256SUMS.txt'
$temp = Join-Path $env:TEMP ('telewhite-setup-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $temp | Out-Null
try {
    $file = Join-Path $temp $setupName
    Write-Host "Скачиваю $($release.name)..."
    Invoke-WebRequest -Uri $setup.browser_download_url -OutFile $file -Headers $headers -UseBasicParsing
    $list = (Invoke-WebRequest -Uri $sums.browser_download_url -Headers $headers -UseBasicParsing).Content
    if ($list -is [byte[]]) { $list = [Text.Encoding]::UTF8.GetString($list) }
    $line = ($list -split "`n") | Where-Object { $_ -match ('^\s*[0-9a-fA-F]{64}\s+\*?' + [regex]::Escape($setupName) + '\s*$') } | Select-Object -First 1
    if (-not $line) { throw 'В SHA256SUMS.txt нет строки установщика.' }
    $expected = ([regex]::Match($line, '[0-9a-fA-F]{64}')).Value.ToLowerInvariant()
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash.ToLowerInvariant()
    if ($actual -ne $expected) {
        throw "SHA-256 не совпал (ожидался $expected, получен $actual), установка отменена."
    }
    Write-Host 'SHA-256 совпал, устанавливаю...'
    $process = Start-Process -FilePath $file -ArgumentList '/SILENT', '/SP-', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Установщик завершился с кодом $($process.ExitCode)." }
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}

$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{1073B41B-AA4D-4B0F-BE6D-B20BB2EE0FB6}_is1'
$dir = (Get-ItemProperty -Path $key -ErrorAction SilentlyContinue).InstallLocation
if (-not $dir) { $dir = Join-Path $env:LOCALAPPDATA 'Programs\Telewhite' }
$dir = $dir.TrimEnd('\')
$exe = Join-Path $dir 'Telewhite.exe'
Write-Host "Готово: $($release.name)"
Write-Host "Папка: $dir"
if (Test-Path -LiteralPath $exe) {
    Start-Process -FilePath $exe -WorkingDirectory $dir
}
