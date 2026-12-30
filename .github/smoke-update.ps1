# End-to-end upgrade in a disposable, account-free Windows runner.
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or
    $env:GITHUB_REPOSITORY -ne 'lucudar/telewhite-build' -or !$IsWindows) {
    throw 'Only run the installer test on a hosted Windows runner.'
}
$source = (Get-Content 'build-ref.txt' -Raw).Trim()
if ($source -notmatch '^[0-9a-f]{40}$') { throw 'Bad source revision.' }
$sha = $source.Substring(0, 10)
$root = Join-Path $env:RUNNER_TEMP "Telewhite QA $env:GITHUB_RUN_ID"
$dir = Join-Path $root 'Telewhite x64'
$exe = Join-Path $dir 'Telewhite.exe'
$marker = Join-Path $dir 'tdata\qa-marker.txt'
$pending = Join-Path $dir 'telewhite_update_pending.txt'
$log = Join-Path $dir 'log.txt'
$journal = Join-Path $dir 'telewhite_update.txt'
$installer = (Resolve-Path 'release\Telewhite-setup-x64.exe').Path
$archive = (Resolve-Path 'release\Telewhite-x64.zip').Path
$manifest = Get-Content 'release\SHA256SUMS.txt'
foreach ($file in $archive, $installer) {
    $expected = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash +
        '  ' + (Split-Path $file -Leaf)
    if ($expected -notin $manifest) { throw "Checksum mismatch for $file" }
}

function Wait-TelewhiteCondition([scriptblock] $Check, [string] $Failure) {
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    do {
        if (& $Check) { return }
        Start-Sleep -Milliseconds 500
    } while ($timer.Elapsed.TotalSeconds -lt 60)
    throw $Failure
}

function Close-TelewhiteTestCopy([System.Diagnostics.Process] $App) {
    $request = Start-Process -FilePath $exe -WorkingDirectory $dir -WindowStyle Hidden -PassThru -ArgumentList '-quit -noupdate'
    if (!$request.WaitForExit(30000) -or !$App.WaitForExit(30000)) {
        throw 'Graceful shutdown timed out.'
    }
    if ($App.ExitCode -ne 0) { throw "Unexpected exit code $($App.ExitCode)." }
}

New-Item $root -ItemType Directory | Out-Null
$previous = 'previous\Telewhite-x64.zip'
if ((Get-FileHash -LiteralPath $previous).Hash -ne '91efa9c22244be7846dc54282dccd22ebdf5ce78e199290fd68f9763e9ba1ab2') {
    throw 'The b106 fixture differs from the published archive.'
}
Expand-Archive -LiteralPath $previous -DestinationPath $dir
Expand-Archive -LiteralPath $archive -DestinationPath (Join-Path $root 'expected')
$wanted = (Get-FileHash -LiteralPath (Join-Path $root 'expected\Telewhite.exe')).Hash
if ((Get-FileHash -LiteralPath $exe).Hash -eq $wanted) { throw 'Expected a new binary.' }

New-Item (Join-Path $dir 'tdata') -ItemType Directory | Out-Null
Set-Content (Join-Path $dir 'tdata\experimental_options.json') '{"skip-url-scheme-register":true}' -Encoding ascii
Set-Content $marker $env:GITHUB_RUN_ID -Encoding ascii
$before = Start-Process -FilePath $exe -WorkingDirectory $dir -WindowStyle Hidden -PassThru -ArgumentList '-noupdate'
Wait-TelewhiteCondition {
    if ($before.HasExited) { throw "b106 quit during startup ($($before.ExitCode))." }
    (Test-Path $log) -and (Select-String -Quiet -LiteralPath $log -SimpleMatch 'Qt version:')
} 'b106 did not finish starting.'
if (!(Select-String -Quiet -LiteralPath $log -SimpleMatch 'Launched version: 7006000')) {
    throw 'The starting app is not b106 of 7.6.'
}
Write-Output 'Previous beta running with a fresh test profile.'

# The same files and arguments as Telewhite::UpdateSetupStart.
Set-Content $pending $sha -Encoding ascii
Set-Content (Join-Path $dir 'telewhite_update_setup.txt') $sha -Encoding ascii
$argsForUpdate = @(
    '/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOCANCEL', '/SP-', '/MERGETASKS=!desktopicon'
    "/DIR=""$dir""", "/LOG=""$root\setup.log""", "/TWUPDATE=""$exe"""
)
$setup = Start-Process -FilePath $installer -WorkingDirectory $root -ArgumentList $argsForUpdate -PassThru -WindowStyle Hidden
Close-TelewhiteTestCopy $before
if (!$setup.WaitForExit(120000) -or $setup.ExitCode -ne 0) { throw 'The update installer failed.' }
Wait-TelewhiteCondition {
    !(Test-Path $pending) -and (Test-Path $journal) -and
        (Select-String -Quiet -LiteralPath $journal -SimpleMatch 'the new build has started') -and
        (Test-Path $log) -and (Select-String -Quiet -LiteralPath $log -SimpleMatch 'Launched version: 7006000')
} 'The new window did not confirm the update to 7.6.'
if ((Get-FileHash -LiteralPath $exe).Hash -ne $wanted) { throw 'Installed and portable binaries differ.' }
if ((Get-Content -LiteralPath $marker -Raw).Trim() -ne $env:GITHUB_RUN_ID) { throw 'Profile marker changed.' }
$after = @(Get-Process -Name Telewhite -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
if ($after.Count -ne 1) { throw 'Expected exactly one restarted process in the installation folder.' }
$null = $after[0].Handle
if ($after[0].WaitForExit(6000)) { throw 'The updated app did not remain open.' }
Close-TelewhiteTestCopy $after[0]
"Verified b106 -> b$env:GITHUB_RUN_NUMBER on Windows x64, with matching installed and portable binaries, preserved test profile marker, window startup and graceful exit." | Tee-Object -FilePath $env:GITHUB_STEP_SUMMARY -Append
