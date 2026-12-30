# World Buff Shot - Discord uploader
# Version: 1.0.0
#
# WoW addons have no network access, so this script runs next to the game. It watches
# the WoW Screenshots folders and posts new screenshots to a Discord webhook, but only
# those carrying the color marker drawn by the addon (/wbs discord). Manual screenshots
# are never sent. It only reads image files and does not touch the game.
#
# The webhook URL is asked for once, then stored encrypted for this Windows account in
# webhook.dat. Run with -Reset to enter another one.

param(
    [string]$WowPath = 'C:\Program Files (x86)\World of Warcraft',
    [switch]$Reset,
    [switch]$LoadOnly   # defines the functions without starting, for tests
)

Add-Type -AssemblyName System.Drawing, System.Net.Http
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$WebhookFile = Join-Path $PSScriptRoot 'webhook.dat'
$WebhookPattern = '^https://((ptb|canary)\.)?discord(app)?\.com/api/(v\d+/)?webhooks/\d+/[\w-]+$'
$MaxBytes = 10MB        # Discord's upload limit
$Marker = 'MGBYCR'      # magenta, green, blue, yellow, cyan, red

# Letter of a saturated color, or '' for anything else.
function Get-ColorLetter([Drawing.Color]$Color) {
    $bits = ''
    foreach ($channel in $Color.R, $Color.G, $Color.B) {
        if ($channel -ge 160) { $bits += '1' } elseif ($channel -le 95) { $bits += '0' } else { return '' }
    }
    switch ($bits) {
        '101' { 'M' } '010' { 'G' } '001' { 'B' } '110' { 'Y' } '011' { 'C' } '100' { 'R' } default { '' }
    }
}

# True when the marker sits in the top left corner of the image.
function Test-Marker([Drawing.Bitmap]$Bitmap) {
    $width = [Math]::Min(300, $Bitmap.Width)
    foreach ($y in 2, 3, 4) {
        if ($y -ge $Bitmap.Height) { break }
        $runs = ''
        $last = ''
        $length = 0
        for ($x = 0; $x -lt $width; $x++) {
            $letter = Get-ColorLetter $Bitmap.GetPixel($x, $y)
            if ($letter -eq $last) { $length++ } else { $last = $letter; $length = 1 }
            # Three pixels in a row: a square, not a blurred edge between two of them.
            if ($letter -and $length -eq 3) { $runs += $letter }
        }
        if ($runs.StartsWith($Marker)) { return $true }
    }
    return $false
}

# Bytes of a finished screenshot, or $null while the game is still writing it.
function Read-Shot([string]$Path) {
    try {
        $stream = [IO.File]::Open($Path, 'Open', 'Read', 'None')
        try {
            $bytes = New-Object byte[] $stream.Length
            $read = 0
            while ($read -lt $bytes.Length) {
                $count = $stream.Read($bytes, $read, $bytes.Length - $read)
                if ($count -le 0) { break }
                $read += $count
            }
        } finally { $stream.Dispose() }
        if ($bytes.Length -gt 0) { return , $bytes }
    } catch [IO.IOException] { }
    return $null
}

function Test-ShotMarker([byte[]]$Bytes) {
    $stream = New-Object IO.MemoryStream(, $Bytes)
    $bitmap = $null
    try {
        $bitmap = New-Object Drawing.Bitmap $stream
        return Test-Marker $bitmap
    } finally {
        if ($bitmap) { $bitmap.Dispose() }
        $stream.Dispose()
    }
}

# Returns 'sent' or the reason of the failure. Never includes the webhook URL.
function Send-Shot([string]$Url, [byte[]]$Bytes, [string]$Name) {
    if ($Bytes.Length -gt $MaxBytes) { return 'the file is over 10 MB' }
    $client = New-Object Net.Http.HttpClient
    try {
        for ($try = 1; $try -le 3; $try++) {
            $form = New-Object Net.Http.MultipartFormDataContent
            $payload = '{"content":"World Buff Shot","allowed_mentions":{"parse":[]}}'
            $form.Add((New-Object Net.Http.StringContent($payload, [Text.Encoding]::UTF8, 'application/json')), 'payload_json')
            $form.Add((New-Object Net.Http.ByteArrayContent(, $Bytes)), 'files[0]', $Name)
            try {
                $response = $client.PostAsync($Url, $form).GetAwaiter().GetResult()
            } catch {
                if ($try -eq 3) { return 'Discord cannot be reached' }
                Start-Sleep -Seconds 2
                continue
            } finally { $form.Dispose() }
            $status = [int]$response.StatusCode
            if ($response.IsSuccessStatusCode) { return 'sent' }
            if ($status -eq 429 -or $status -ge 500) {
                $wait = 2
                if ($response.Headers.RetryAfter -and $response.Headers.RetryAfter.Delta) {
                    $wait = [Math]::Min(30, [Math]::Ceiling($response.Headers.RetryAfter.Delta.TotalSeconds))
                }
                Start-Sleep -Seconds $wait
                continue
            }
            if ($status -eq 401 -or $status -eq 404) {
                return 'this webhook no longer exists, run again with -Reset'
            }
            return "Discord answered $status"
        }
        return 'Discord is busy, gave up after 3 tries'
    } finally { $client.Dispose() }
}

function Get-Webhook {
    if (-not $Reset -and (Test-Path $WebhookFile)) {
        try {
            $secure = Get-Content $WebhookFile | ConvertTo-SecureString -ErrorAction Stop
            return (New-Object Net.NetworkCredential('', $secure)).Password
        } catch { Write-Host 'The saved webhook cannot be read, please enter it again.' }
    }
    Write-Host 'In Discord: channel settings > Integrations > Webhooks > New Webhook > Copy Webhook URL.'
    while ($true) {
        $secure = Read-Host 'Paste the webhook URL (hidden), then press Enter' -AsSecureString
        $url = (New-Object Net.NetworkCredential('', $secure)).Password.Trim()
        if ($url -match $WebhookPattern) {
            ConvertTo-SecureString $url -AsPlainText -Force | ConvertFrom-SecureString | Set-Content $WebhookFile
            return $url
        }
        Write-Host 'This is not a Discord webhook URL.'
    }
}

function Get-Shots {
    # Not -Include: Windows PowerShell finds nothing with it when a folder is a wildcard.
    Get-ChildItem (Join-Path $WowPath '_*_\Screenshots\*') -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in '.jpg', '.jpeg', '.png' }
}

function Start-Watching([string]$Url) {
    $seen = @{}
    Get-Shots | ForEach-Object { $seen[$_.FullName] = $true }
    Write-Host "$($seen.Count) existing screenshots found, they will not be sent."
    Write-Host 'Watching for World Buff Shot screenshots. Close this window to stop.'
    while ($true) {
        foreach ($file in Get-Shots) {
            if ($seen[$file.FullName]) { continue }
            $bytes = Read-Shot $file.FullName
            if (-not $bytes) { continue }   # still being written: next pass
            $seen[$file.FullName] = $true
            $time = Get-Date -Format 'HH:mm:ss'
            try {
                if (Test-ShotMarker $bytes) {
                    Write-Host "$time $($file.Name): $(Send-Shot $Url $bytes $file.Name)"
                } else {
                    Write-Host "$time $($file.Name): not from the addon, ignored"
                }
            } catch { Write-Host "$time $($file.Name): unreadable image, ignored" }
        }
        Start-Sleep -Seconds 1
    }
}

if ($LoadOnly) { return }
if (-not (Test-Path $WowPath)) {
    Write-Host "World of Warcraft was not found in $WowPath. Use -WowPath to set its folder."
    return
}
Start-Watching (Get-Webhook)
