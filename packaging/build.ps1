<#
Builds the four game packages and zips them.
  powershell -ExecutionPolicy Bypass -File packaging\build.ps1 [-GameDir game] [-OutDir build] [-Godot path\to\Godot_..._console.exe] [-NoZip]
Output (in OutDir): <Name>-Client-Windows, <Name>-Client-Linux, <Name>-Server-Windows, <Name>-Server-Linux (+ .zip).
The game name comes from application/config/name in project.godot (one place); {{GAME}} and {{FILE}} in the template files are replaced.
The script stops with an error when an export prints ERROR lines.
#>
param(
  [string]$GameDir = "",
  [string]$OutDir = "",
  [string]$Godot = "",
  [switch]$NoZip
)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
if (-not $GameDir) { $GameDir = Join-Path $root "game" }
if (-not $OutDir) { $OutDir = Join-Path $root "build" }
if (-not $Godot) { $Godot = Join-Path $root ".tools\godot\Godot_v4.8-stable_win64_console.exe" }
$GameDir = (Resolve-Path $GameDir).Path
# The one place the name comes from: the project setting. FILE is the same without characters unsafe in file names.
$GameName = ([regex]::Match((Get-Content (Join-Path $GameDir "project.godot") -Raw), 'config/name="([^"]+)"')).Groups[1].Value
if (-not $GameName) { throw "application/config/name is not set in project.godot" }
$FileName = $GameName -replace '[^A-Za-z0-9]', ''
New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$stage = Join-Path $OutDir "_export"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }

function Export-Preset([string]$preset, [string]$dir, [string]$file) {
  $target = Join-Path $stage "$dir\$file"
  New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
  Write-Host "== exporting $preset"
  # With "Stop", Windows PowerShell ends the script at the first line on stderr, even a harmless warning; the lines are judged below.
  $ErrorActionPreference = "Continue"
  $log = & $Godot --headless --path $GameDir --export-release $preset $target 2>&1 | Out-String
  $ErrorActionPreference = "Stop"
  $errors = $log -split "`r?`n" | Where-Object { $_ -match "^(SCRIPT )?ERROR" -or $_ -match "export failed" }
  if ($LASTEXITCODE -ne 0 -or $errors) {
    Write-Host $log
    throw "Export of '$preset' failed: $($errors -join '; ')"
  }
  if (-not (Test-Path $target)) { throw "Export of '$preset' produced no file" }
}

function New-Package([string]$name, [string]$stageDir, [string[]]$extra) {
  $pkg = Join-Path $OutDir $name
  if (Test-Path $pkg) { Remove-Item -Recurse -Force $pkg }
  New-Item -ItemType Directory -Force $pkg | Out-Null
  Copy-Item (Join-Path $stage "$stageDir\*") $pkg -Recurse
  foreach ($old in Get-ChildItem $pkg -File | Where-Object { $_.Name -like "game*" }) { Rename-Item $old.FullName ($old.Name -replace '^game', $FileName) }
  foreach ($f in $extra) {
    $src = ($f -split "=")[0]; $dest = if ($f.Contains("=")) { ($f -split "=", 2)[1].Replace("{{GAME}}", $GameName).Replace("{{FILE}}", $FileName) } else { $f }   # "source=name in the package"
    $text = (Get-Content (Join-Path $PSScriptRoot $src) -Raw).Replace("{{GAME}}", $GameName).Replace("{{FILE}}", $FileName)
    [System.IO.File]::WriteAllText((Join-Path $pkg $dest), $text, (New-Object System.Text.UTF8Encoding $false))
  }
  if ($stageDir -eq "linux-server") {
    $relaySrc = Join-Path $root "relay"
    if (Test-Path $relaySrc) { Copy-Item $relaySrc (Join-Path $pkg "relay") -Recurse }
  }
  if (-not $NoZip) {
    $zip = "$pkg.zip"
    if (Test-Path $zip) { Remove-Item $zip }
    Compress-Archive -Path "$pkg\*" -DestinationPath $zip
  }
  Write-Host "   -> $pkg"
}

# FFmpeg (LGPL build, separate program) for clip videos. Download it into .tools\ffmpeg first (see .tools\ffmpeg\README.txt).
function Add-Ffmpeg([string]$pkgName, [string]$platform) {
  $src = Get-ChildItem (Join-Path $root ".tools\ffmpeg\$platform") -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $src) { Write-Warning "No FFmpeg for $platform in .tools\ffmpeg: $pkgName will keep clips as AVI files."; return }
  $dest = Join-Path (Join-Path $OutDir $pkgName) "ffmpeg"
  New-Item -ItemType Directory -Force $dest | Out-Null
  foreach ($exe in @("ffmpeg", "ffmpeg.exe")) { $f = Join-Path $src.FullName "bin\$exe"; if (Test-Path $f) { Copy-Item $f $dest } }
  Copy-Item (Join-Path $src.FullName "LICENSE.txt") $dest
  $text = (Get-Content (Join-Path $PSScriptRoot "FFMPEG-README.txt") -Raw).Replace("{{GAME}}", $GameName).Replace("{{PLATFORM}}", $platform)
  [System.IO.File]::WriteAllText((Join-Path $dest "README.txt"), $text, (New-Object System.Text.UTF8Encoding $false))
  if (-not $NoZip) { $zip = (Join-Path $OutDir $pkgName) + ".zip"; if (Test-Path $zip) { Remove-Item $zip }; Compress-Archive -Path ((Join-Path $OutDir $pkgName) + "\*") -DestinationPath $zip }
}

Export-Preset "Windows Client" "win-client" "game.exe"
Export-Preset "Linux Client" "linux-client" "game.x86_64"
Export-Preset "Windows Server" "win-server" "gameServer.exe"
Export-Preset "Linux Server" "linux-server" "gameServer.x86_64"

New-Package "$FileName-Client-Windows" "win-client" @("README-CLIENT.md", "start_safe.bat={{GAME}} (safe graphics).bat")
New-Package "$FileName-Client-Linux" "linux-client" @("README-CLIENT.md", "start_safe.sh={{GAME}} (safe graphics).sh")
Add-Ffmpeg "$FileName-Client-Windows" "win64"
Add-Ffmpeg "$FileName-Client-Linux" "linux64"
New-Package "$FileName-Server-Windows" "win-server" @("server.cfg", "start_server.bat", "README-SERVER.md")
New-Package "$FileName-Server-Linux" "linux-server" @("server.cfg", "start_server.sh", "README-SERVER.md")
Remove-Item -Recurse -Force $stage
Write-Host "Done: $OutDir"
