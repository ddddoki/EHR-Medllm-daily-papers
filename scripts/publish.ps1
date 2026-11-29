param(
    [string]$ReportDate = '',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $ReportDate) {
    $beijingZone = [TimeZoneInfo]::FindSystemTimeZoneById('China Standard Time')
    $ReportDate = [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $beijingZone).ToString('yyyy-MM-dd')
}
if ($ReportDate -notmatch '^\d{4}-\d{2}-\d{2}$') {
    throw 'ReportDate must use YYYY-MM-DD.'
}
[DateTime]::ParseExact($ReportDate, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) | Out-Null
$reportPath = Join-Path $repoRoot ($ReportDate + '.md')
if (-not (Test-Path -LiteralPath $reportPath -PathType Leaf)) {
    throw ('Report does not exist: ' + $reportPath)
}
$publishFiles = @('.gitignore', 'README.md', 'config.json', 'history.json', 'scripts/publish.ps1', ($ReportDate + '.md'))
foreach ($relativePath in $publishFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $repoRoot $relativePath) -PathType Leaf)) {
        throw ('Missing publish file: ' + $relativePath)
    }
}
if ($DryRun) {
    $publishFiles
    exit 0
}
$remoteUrl = & git -C $repoRoot remote get-url origin 2>$null
if ($LASTEXITCODE -ne 0 -or -not $remoteUrl) {
    throw 'GitHub origin is not configured; the report remains saved locally.'
}
if ($remoteUrl -notmatch '^(https://github\.com/[^/\s]+/[^/\s]+(?:\.git)?|git@github\.com:[^/\s]+/[^/\s]+(?:\.git)?)$') {
    throw 'Expected a GitHub origin URL without embedded credentials.'
}
$previousPrompt = $env:GIT_TERMINAL_PROMPT
$previousGcm = $env:GCM_INTERACTIVE
try {
    $env:GIT_TERMINAL_PROMPT = '0'
    $env:GCM_INTERACTIVE = 'Never'
    $stagedBefore = @(& git -C $repoRoot diff --cached --name-only)
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect the Git index.' }
    $unexpectedStaged = @($stagedBefore | Where-Object { $_ -notin $publishFiles })
    if ($unexpectedStaged.Count -gt 0) {
        throw 'Unrelated files are staged; review the Git index before publishing.'
    }
    & git -C $repoRoot add -- @publishFiles
    if ($LASTEXITCODE -ne 0) { throw 'Git staging failed.' }
    & git -C $repoRoot diff --cached --quiet
    $diffExit = $LASTEXITCODE
    if ($diffExit -eq 1) {
        & git -C $repoRoot commit -m ('docs: paper digest ' + $ReportDate)
        if ($LASTEXITCODE -ne 0) { throw 'Git commit failed.' }
    } elseif ($diffExit -ne 0) {
        throw 'Could not check staged changes.'
    }
    & git -C $repoRoot push -u origin main
    if ($LASTEXITCODE -ne 0) {
        throw 'Git push failed; the local report and commit are preserved.'
    }
} finally {
    $env:GIT_TERMINAL_PROMPT = $previousPrompt
    $env:GCM_INTERACTIVE = $previousGcm
}
