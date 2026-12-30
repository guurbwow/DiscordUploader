# Runs all tests in a temporary folder. upload.ps1 also makes the images watch.ps1 needs.
$script = Join-Path (Split-Path $PSScriptRoot) 'DiscordUpload.ps1'
$work = Join-Path ([IO.Path]::GetTempPath()) "WorldBuffShotTests-$PID"
try {
    & "$PSScriptRoot\upload.ps1" -Script $script -Work $work
    & "$PSScriptRoot\watch.ps1" -Script $script -Work $work
} finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}