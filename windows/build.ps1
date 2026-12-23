# Builds Mast-Setup-<version>.exe into windows/out. Needs the .NET 10 SDK and Inno Setup 6.
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $files = "$here\out\files"
function Do-It { & $args[0] $args[1..($args.Count - 1)]; if ($LASTEXITCODE -ne 0) { throw "$($args[0]) failed" } }
if (Test-Path "$here\out") { Remove-Item "$here\out" -Recurse }
foreach ($p in 'Service', 'App') { Do-It dotnet publish "$here\$p" -c Release -r win-x64 --self-contained -o $files }
Do-It dotnet run --project "$here\Render" -c Release -- --icon "$files\mast.ico"
$version = ([xml](Get-Content "$here\Directory.Build.props")).Project.PropertyGroup.Version
$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
Do-It $iscc /Q "/DVersion=$version" "/DFiles=$files" "/O$here\out" "$here\Installer\mast.iss"
Get-ChildItem "$here\out\*.exe" | Format-Table Name, Length
