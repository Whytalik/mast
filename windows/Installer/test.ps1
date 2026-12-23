# Installs the real thing, looks whether it works, updates over itself and removes it. For GitHub only: it changes this computer.
$ErrorActionPreference = 'Stop'
if (-not $env:GITHUB_ACTIONS) { throw 'This changes the hosts file and the services of this computer.' }
$hosts = "$env:SystemRoot\System32\drivers\etc\hosts"; $app = "$env:ProgramFiles\Mast"; $bad = 0
$before = [Convert]::ToBase64String([IO.File]::ReadAllBytes($hosts))
function Check($what, $ok) { if ($ok) { "ok   $what" } else { "FAIL $what"; $script:bad++ } }
function Ask($question) {
  $p = [IO.Pipes.NamedPipeClientStream]::new('.', 'mast', 'InOut'); $p.Connect(10000)
  $w = [IO.StreamWriter]::new($p); $w.WriteLine($question); $w.Flush()
  ([IO.StreamReader]::new($p)).ReadLine() | ConvertFrom-Json; $p.Dispose()
}
function Soon($test) { foreach ($i in 1..60) { if (& $test) { return $true }; Start-Sleep -Milliseconds 250 }; $false }
function Run($exe, $list) { $p = Start-Process $exe $list -PassThru -Wait; $p.ExitCode }

$setup = (Get-ChildItem "$PSScriptRoot\..\out\Mast-Setup-*.exe").FullName
Check 'installs' ((Run $setup '/VERYSILENT /SUPPRESSMSGBOXES') -eq 0)
Check 'the licenses of its libraries come along' ((Get-ChildItem "$app\licenses").Count -ge 10)
Check 'service runs' (Soon { (Get-Service MastService).Status -eq 'Running' })
Check 'nothing is closed before the setup' ([Convert]::ToBase64String([IO.File]::ReadAllBytes($hosts)) -eq $before)
Check 'settings are kept from other users' ((Get-Acl "$env:ProgramData\Mast").Access.IdentityReference.Value -notmatch 'Users|Everyone')
$a = Ask '{"op":"apply","config":{"setupDone":true,"adult":false,"groups":[{"name":"T","domains":["example.com"]}]}}'
Check 'settings are accepted' $a.ok
Check 'a site is closed' (Soon { Clear-DnsClientCache; -not (Resolve-DnsName example.com -Type A -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -and $_.IPAddress -ne '0.0.0.0' }) })

$run = Start-Process "$app\Mast.exe" -PassThru
Start-Sleep 8
Check 'the app stays open' (-not $run.HasExited)
$log = "$env:LOCALAPPDATA\Mast\Mast.log"
Check 'the app has started' ((Test-Path $log) -and (Select-String 'started' $log -Quiet) -and -not (Select-String 'stopped:' $log -Quiet))
$run.Refresh(); Check 'its window is there' ($run.MainWindowHandle -ne 0)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Shot($name) {
  $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = [Drawing.Bitmap]::new($b.Width, $b.Height)
  [Drawing.Graphics]::FromImage($i).CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $i.Save("$PSScriptRoot\..\out\$name.png")
}
Shot 'desktop'
# a break that was going on when Mast closed goes on when it opens
Stop-Process $run; Start-Sleep 1
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
"{`"BreakEnd`":$($now + 14),`"Seen`":$now,`"Due`":$now}" | Set-Content "$env:LOCALAPPDATA\Mast\state.json"
$run = Start-Process "$app\Mast.exe" '--background' -PassThru
Start-Sleep 5; Shot 'break'
Check 'the break is on' (Select-String 'break started' $log -Quiet)
Check 'and ends' (Soon { Select-String 'break finished, today: 1' $log -Quiet })
Check 'without a crash' (-not $run.HasExited -and -not (Select-String 'stopped:' $log -Quiet))

Stop-Process $run
& "$PSScriptRoot\..\Render\bin\Release\net10.0-windows10.0.19041.0\Render.exe" --clicks; $bad += $LASTEXITCODE
Check 'updates over itself' ((Run $setup '/VERYSILENT /SUPPRESSMSGBOXES') -eq 0)
Check 'settings stay' (Soon { (Ask '{"op":"state"}').config.setupDone })
Check 'uninstalls' ((Run "$app\unins000.exe" '/VERYSILENT /SUPPRESSMSGBOXES') -eq 0)
Check 'hosts is as it was' (Soon { [Convert]::ToBase64String([IO.File]::ReadAllBytes($hosts)) -eq $before })
Check 'no service, no folder, no rules left' (-not (Get-Service MastService -ErrorAction SilentlyContinue) -and -not (Test-Path "$env:ProgramData\Mast") -and -not (Test-Path 'HKLM:\SOFTWARE\Policies\BraveSoftware'))
if ($bad) { Get-Content $log -ErrorAction SilentlyContinue; Get-Content "$env:ProgramData\Mast\service.log" -ErrorAction SilentlyContinue }
"$bad failed"; exit $bad
