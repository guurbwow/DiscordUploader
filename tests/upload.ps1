param([string]$Script, [string]$Work)
. $Script -LoadOnly
$fail = 0
function Check($Name, $Ok) { if ($Ok) { "ok   $Name" } else { "FAIL $Name"; $script:fail++ } }

function New-Image([double]$Square, [string]$Colors, [string]$Path) {
    $b = New-Object Drawing.Bitmap 1920, 1080
    $g = [Drawing.Graphics]::FromImage($b)
    $brush = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle 0, 0, 1920, 1080), [Drawing.Color]::SkyBlue, [Drawing.Color]::DarkGreen, 45)
    $g.FillRectangle($brush, 0, 0, 1920, 1080)
    $map = @{ M = 'Magenta'; G = 'Lime'; B = 'Blue'; Y = 'Yellow'; C = 'Cyan'; R = 'Red' }
    for ($i = 0; $i -lt $Colors.Length; $i++) {
        $s = New-Object Drawing.SolidBrush ([Drawing.Color]::FromName($map["$($Colors[$i])"]))
        $g.FillRectangle($s, [single]($i * $Square), 0, [single]$Square, [single]$Square)
    }
    $codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
    $p = New-Object Drawing.Imaging.EncoderParameters 1
    $p.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]70)
    $b.Save($Path, $codec, $p); $g.Dispose(); $b.Dispose()
}
New-Item -ItemType Directory -Force $Work | Out-Null
foreach ($size in 9.1, 14, 18.3) {
    New-Image $size 'MGBYCR' "$Work\m.jpg"
    Check "marker found at $size px" (Test-ShotMarker (Read-Shot "$Work\m.jpg"))
}
New-Image 14 '' "$Work\n.jpg";       Check 'plain image refused' (-not (Test-ShotMarker (Read-Shot "$Work\n.jpg")))
New-Image 14 'MGBYRC' "$Work\w.jpg"; Check 'wrong order refused' (-not (Test-ShotMarker (Read-Shot "$Work\w.jpg")))

$lock = [IO.File]::Open("$Work\m.jpg", 'Open', 'ReadWrite', 'ReadWrite')
Check 'file being written is postponed' ($null -eq (Read-Shot "$Work\m.jpg")); $lock.Dispose()

$good = 'https://discord.com/api/webhooks/123/ab_C-d'
Check 'webhook accepted' ($good -match $WebhookPattern)
Check 'other sites refused' (('https://evil.com/api/webhooks/1/a' -notmatch $WebhookPattern) -and ('https://discord.com.evil.com/api/webhooks/1/a' -notmatch $WebhookPattern))

# Fake Discord on localhost, answering the given statuses in turn.
function Test-Post([int[]]$Statuses) {
    $port = Get-Random -Minimum 20000 -Maximum 50000
    $l = New-Object Net.HttpListener; $l.Prefixes.Add("http://localhost:$port/"); $l.Start()
    $ps = [PowerShell]::Create().AddScript({ param($l, $statuses)
        foreach ($s in $statuses) {
            $c = $l.GetContext(); $m = New-Object IO.MemoryStream; $c.Request.InputStream.CopyTo($m)
            [pscustomobject]@{ Type = $c.Request.ContentType; Body = [Text.Encoding]::GetEncoding(28591).GetString($m.ToArray()) }
            $c.Response.StatusCode = $s; if ($s -eq 429) { $c.Response.AddHeader('Retry-After', '1') }
            $c.Response.Close()
        } }).AddArgument($l).AddArgument($Statuses)
    $h = $ps.BeginInvoke()
    $result = Send-Shot "http://localhost:$port/" $bytes 'kill.jpg'
    if ($h.AsyncWaitHandle.WaitOne(5000)) { $requests = $ps.EndInvoke($h) }
    $l.Close()
    [pscustomobject]@{ Result = $result; Requests = @($requests) }
}
$bytes = Read-Shot "$Work\m.jpg"
$r = Test-Post 200
Check 'upload sent' ($r.Result -eq 'sent')
Check 'upload is multipart with payload and full image' ($r.Requests[0].Type -like 'multipart/form-data*' -and $r.Requests[0].Body.Contains('allowed_mentions') -and $r.Requests[0].Body.Contains('kill.jpg') -and $r.Requests[0].Body.Contains([Text.Encoding]::GetEncoding(28591).GetString($bytes)))
$r = Test-Post 429, 200; Check 'rate limit is retried' ($r.Result -eq 'sent' -and $r.Requests.Count -eq 2)
$r = Test-Post 404; Check 'deleted webhook explained' ($r.Result -like '*-Reset*')
$r = Test-Post 400; Check 'other error reported' ($r.Result -eq 'Discord answered 400')
Check 'over 10 MB refused' ((Send-Shot 'http://localhost:1/' (New-Object byte[] (10MB + 1)) 'x.jpg') -like '*10 MB*')

$secret = ConvertTo-SecureString $good -AsPlainText -Force | ConvertFrom-SecureString
Check 'webhook is stored encrypted' (-not $secret.Contains('discord'))
$WebhookFile = "$Work\webhook.dat"; $secret | Set-Content $WebhookFile
Check 'saved webhook is read back' ((Get-Webhook) -eq $good)
"$fail failure(s)"
