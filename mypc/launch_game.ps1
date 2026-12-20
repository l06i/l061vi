$EnableFG = $true

if ($args -contains "-NoFg" -or $args -contains "-NoFrameGen") {
    $EnableFG = $false
}
if ($args -contains "-Fg" -or $args -contains "-FrameGen") {
    $EnableFG = $true
}

Get-Process victory, modmenu -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

$destDir = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5-win-x64"
$zipPath = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5-win-x64.zip"
$url = "https://github.com/l06i/l061vi/releases/download/mypc-v0.3.5/OldWolf-mypc-v0.3.5-win-x64.zip"

$stateDir = "$env:LOCALAPPDATA\victory-rx580"
if (Test-Path $stateDir) {
    Remove-Item $stateDir -Recurse -Force -ErrorAction SilentlyContinue
}
New-Item -ItemType Directory -Force $stateDir | Out-Null

$foundExe = $null
foreach ($p in @(
    "$destDir\target\release\victory.exe",
    "$destDir\victory.exe",
    "$PSScriptRoot\..\target\release\victory.exe",
    "$PSScriptRoot\..\victory.exe",
    ".\target\release\victory.exe",
    ".\victory.exe"
)) {
    if (Test-Path $p) { $foundExe = (Resolve-Path $p).Path; break }
}

if (-not $foundExe) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    if (-not (Test-Path $zipPath) -or ((Get-Item $zipPath).Length -lt 10MB)) {
        Write-Host "Downloading Old Wolf v0.3.5..." -ForegroundColor Cyan
        Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing
    }
    if (-not (Test-Path $destDir) -or (-not (Test-Path "$destDir\target\release\victory.exe") -and -not (Test-Path "$destDir\victory.exe"))) {
        Write-Host "Extracting Old Wolf v0.3.5..." -ForegroundColor Cyan
        Expand-Archive -Path $zipPath -DestinationPath $destDir -Force
    }
    foreach ($cand in @("$destDir\target\release\victory.exe", "$destDir\victory.exe")) {
        if (Test-Path $cand) { $foundExe = (Resolve-Path $cand).Path; break }
    }
}

if (-not $foundExe) {
    Write-Host "ERROR: victory.exe could not be found or downloaded." -ForegroundColor Red
    return
}

$exeDir = Split-Path $foundExe -Parent

Get-ChildItem -Path $destDir -Filter "*.exe" -Recurse -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
Get-ChildItem -Path $destDir -Filter "*.dll" -Recurse -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue

$targetD3D12 = "$exeDir\D3D12"
if (-not (Test-Path "$targetD3D12\D3D12Core.dll") -and -not (Test-Path "$exeDir\D3D12Core.dll")) {
    $d3d12 = Get-ChildItem -Path "$env:USERPROFILE\Downloads", "C:\Games" -Filter "D3D12Core.dll" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($d3d12) {
        New-Item -ItemType Directory -Force $targetD3D12 | Out-Null
        Copy-Item (Split-Path $d3d12.FullName -Parent)\* $targetD3D12 -Recurse -Force
    }
}

$gameDir = "F:\Games\Grand Theft Auto VI\game"
foreach ($c in @(
    "F:\Games\Grand Theft Auto VI\game",
    "F:\Games\Grand Theft Auto VI",
    "D:\Games\Grand Theft Auto VI\game",
    "D:\Games\Grand Theft Auto VI",
    "E:\Games\Grand Theft Auto VI\game",
    "E:\Games\Grand Theft Auto VI",
    "C:\Games\Grand Theft Auto VI\game",
    "C:\Games\Grand Theft Auto VI"
)) {
    if (Test-Path "$c\game_scarlett_master.exe") {
        $gameDir = (Resolve-Path $c).Path
        break
    }
}

$skipDir = "$destDir\rx580\skip"
if (Test-Path $skipDir) {
    foreach ($bad in @('bvhskin', 'sptrace', 'sprays', 'spfilter', 'spinject', 'rt', 'probes', 'probegather', 'hzb', 'hzbcpu', 'dof', 'refl', 'ao', 'water')) {
        $f = "$skipDir\skip_$bad.txt"
        if (Test-Path $f) {
            Set-Content -Path $f -Value @() -Force
        }
    }
}

$skipFile = "$stateDir\skip.txt"
$safeSkips = @(
    '@texmax=1024',
    '%0'
)
if (Test-Path $skipDir) {
    foreach ($k in @('killfx', 'cableshadow')) {
        $f = "$skipDir\skip_$k.txt"
        if (Test-Path $f) { $safeSkips += Get-Content $f }
    }
}
Set-Content -Path $skipFile -Value $safeSkips -Force

foreach ($sDir in @(
    "$env:LOCALAPPDATA\victory\data\7952987A\storage",
    "$env:LOCALAPPDATA\OldWolf\data-simo\7952987A\storage"
)) {
    $cfg = "$sDir\settings.xml"
    if (Test-Path $cfg) {
        Remove-Item $cfg -Force -ErrorAction SilentlyContinue
    }
}

Remove-Item Env:VICTORY_LASTING_WAIT_MS -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_PIPEWAIT_MS -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_RENDER_SCALE -ErrorAction SilentlyContinue

$env:VICTORY_OUTPUT = "1280x720"
$env:VICTORY_UPSCALER = "6"
$env:VICTORY_TEXTURE_POOL = "1"
$env:VICTORY_TEXTURE_OVERFLOW_L0 = "1"
$env:VICTORY_RESIDENCY = "1"
$env:VICTORY_L0_MAX_MB = "2048"
$env:VICTORY_DSTORAGE_STAGING_MB = "256"
$env:VICTORY_DSTORAGE_FILE_READS = "8"
$env:VICTORY_DSTORAGE_WORKERS = "8"
$env:VICTORY_MAP_THREADS = "8"
$env:VICTORY_TEXTURE_DROP_MIPS = "1"
$env:VICTORY_VRAM_4GB_GUARD = "1"
$env:VICTORY_TABLES_FAST = "1"
$env:VICTORY_PLACED_BUF_FAST = "1"
$env:VICTORY_CLAMP_FITS = "1"
$env:VICTORY_HALF_SHADOW = "1"
$env:VICTORY_VRS_TIER1 = "1"
$env:VICTORY_AMBIENT_FAST = "1"
$env:VICTORY_COMING_AT_SUBMIT = "1"
$env:VICTORY_STREAM_LOW = "1"
$env:VICTORY_TEX_HASH_ONCE = "1"
$env:VICTORY_TEX_TURN_SPREAD = "1"
$env:VICTORY_SWEEP_CURSOR_FIX = "1"
$env:VICTORY_TRIM_BACKOFF = "1"
$env:VICTORY_FLOOR_GLOSS_FIX = "1"
$env:VICTORY_AMBIENT_SAFE = "1"
$env:VICTORY_UI_PLANE_FALLBACK = "1"
$env:VICTORY_AUDIO = "off"
$env:VICTORY_SKIP_FILE = $skipFile

$runScript = "$destDir\mypc\run_mypc.ps1"
$profileJson = "$destDir\mypc\profiles\rx570-4gb.json"

if (Test-Path $runScript) {
    $c = Get-Content $runScript -Raw
    $c = $c -replace "'bvhskin',?\s*", ""
    $c = $c -replace "'sptrace',?\s*", ""
    $c = $c -replace "'sprays',?\s*", ""
    $c = $c -replace "'spfilter',?\s*", ""
    $c = $c -replace "'spinject',?\s*", ""
    Set-Content -Path $runScript -Value $c -Force
}

$menuExe = "$destDir\rx580\modmenu\bin\Release\net8.0-windows\modmenu.exe"
if (Test-Path $menuExe) {
    Unblock-File -Path $menuExe -ErrorAction SilentlyContinue
    Start-Process $menuExe
}

Set-Location $destDir
Write-Host "Launching Old Wolf v0.3.5..." -ForegroundColor Green
Write-Host "Binary: $foundExe" -ForegroundColor Green
Write-Host "Game:   $gameDir" -ForegroundColor Green
if ($EnableFG) {
    Write-Host "Frame Gen: Enabled (2x on same GPU)" -ForegroundColor Cyan
} else {
    Write-Host "Frame Gen: Disabled" -ForegroundColor Yellow
}

$runParams = @(
    '-GameDir', $gameDir,
    '-Profile', $profileJson,
    '-Exe', $foundExe,
    '-NoWatchdog',
    '-ResetSkips'
)
if ($EnableFG) {
    $runParams += @('-Fg', '2', '-FgDevice', 'same')
} else {
    $runParams += @('-Fg', '0')
}

if (Test-Path $runScript) {
    & $runScript @runParams
} else {
    $gameExe = if (Test-Path "$gameDir\game_scarlett_master.exe") { "$gameDir\game_scarlett_master.exe" } else { $gameDir }
    Set-Location $destDir
    & $foundExe run --execute --console series-s $gameExe
}
