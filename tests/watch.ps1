param([string]$Script, [string]$Work)
# End to end: the real watching loop, a fake WoW folder and a fake Discord on localhost.
$wow = "$Work\wow (x86) $(Get-Random)"
$dir = "$wow\_forever_\Screenshots"
New-Item -ItemType Directory -Force $dir | Out-Null
Copy-Item "$Work\m.jpg" "$dir\old.jpg"
$port = Get-Random -Minimum 20000 -Maximum 50000
$l = New-Object Net.HttpListener; $l.Prefixes.Add("http://localhost:$port/"); $l.Start()
$ps = [PowerShell]::Create().AddScript({ param($Script, $Wow, $Url)
    . $Script -LoadOnly -WowPath $Wow
    Start-Watching $Url }).AddArgument($Script).AddArgument($wow).AddArgument("http://localhost:$port/")
$h = $ps.BeginInvoke()
Start-Sleep -Seconds 3
Copy-Item "$Work\n.jpg" "$dir\manual.jpg"
Copy-Item "$Work\m.jpg" "$dir\kill.jpg"
$names = @()
$until = (Get-Date).AddSeconds(8)
$ctx = $l.GetContextAsync()
while ((Get-Date) -lt $until) {
    if ($ctx.Wait(200)) {
        $c = $ctx.Result; $m = New-Object IO.MemoryStream; $c.Request.InputStream.CopyTo($m)
        $body = [Text.Encoding]::GetEncoding(28591).GetString($m.ToArray())
        $names += [regex]::Match($body, 'filename="?([^";\r\n]+)').Groups[1].Value
        $c.Response.StatusCode = 200; $c.Response.Close()
        $ctx = $l.GetContextAsync()
    }
}
$ps.Stop(); $l.Close()
$ps.Streams.Information | ForEach-Object { "   window: $_" }
"uploaded: $($names -join ', ')"
if ($names.Count -eq 1 -and $names[0] -eq 'kill.jpg') { 'ok   only the new addon screenshot is uploaded, once' } else { 'FAIL' }
