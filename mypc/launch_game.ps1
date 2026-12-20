$EnableFG = $true
$FgMultiplier = 2
$FgDevice = "same"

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
if ($EnableFG) {
    $safeSkips = @(
        "@fg=$FgMultiplier",
        "@fg_min_fps=0"
    ) + $safeSkips
}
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

$gameExe = $null
foreach ($c in @(
    "F:\Games\Grand Theft Auto VI\game\game_scarlett_master.exe",
    "F:\Games\Grand Theft Auto VI\game_scarlett_master.exe",
    "D:\Games\Grand Theft Auto VI\game\game_scarlett_master.exe",
    "D:\Games\Grand Theft Auto VI\game_scarlett_master.exe",
    "E:\Games\Grand Theft Auto VI\game\game_scarlett_master.exe",
    "E:\Games\Grand Theft Auto VI\game_scarlett_master.exe",
    "C:\Games\Grand Theft Auto VI\game\game_scarlett_master.exe",
    "C:\Games\Grand Theft Auto VI\game_scarlett_master.exe"
)) {
    if (Test-Path $c) { $gameExe = (Resolve-Path $c).Path; break }
}
if (-not $gameExe) {
    $gameExe = "F:\Games\Grand Theft Auto VI\game\game_scarlett_master.exe"
}

Remove-Item Env:VICTORY_LASTING_WAIT_MS -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_PIPEWAIT_MS -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_RENDER_SCALE -ErrorAction SilentlyContinue

if ($EnableFG) {
    $env:VICTORY_IGPU_FG = "$FgMultiplier"
    $env:VICTORY_IGPU_FG_DEVICE = $FgDevice
    $env:VICTORY_IGPU_FG_MIN_FPS = "0"
} else {
    Remove-Item Env:VICTORY_IGPU_FG -ErrorAction SilentlyContinue
    Remove-Item Env:VICTORY_IGPU_FG_DEVICE -ErrorAction SilentlyContinue
    Remove-Item Env:VICTORY_IGPU_FG_MIN_FPS -ErrorAction SilentlyContinue
}

$env:VICTORY_OUTPUT = "1280x720"
$env:VICTORY_UPSCALER = "6"
$env:VICTORY_PANEL = "1"
$env:VICTORY_AMBIENT = "1"
$env:VICTORY_AMBIENT_FLOOR = "0.15"
$env:VICTORY_SKIP_CLEAR = "1"
$env:VICTORY_SKIP_MOVIES = "1"
$env:VICTORY_PROCESS_PRIORITY = "normal"
$env:VICTORY_TITLE_HIGHEST = "-1"
$env:VICTORY_THIN = "1"
$env:VICTORY_PIPELINE_BOOK = "1"
$env:VICTORY_CPU_PROFILE = "1"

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

$patch = @(
    '0x28d0d60=31c0c3:ffc9f7c1f7ffffff0f94c0c3',
    '0x1c9bea0=31c085c9b980000000c605c48b8b0601909090c4e279f7c9890582578b0683c007890d61578b0689055f578b06c3:31c085c9b980000000c605c48b8b06010f9fc0c4e279f7c9890582578b0683c007890d61578b0689055f578b06c3',
    '0x224360a=b8cdcc4c3d8905ebabf107c5f96ec090:c5fa1086d4000000c5fa1105e6abf107',
    '0x2243651=c705f161600400006040909090909090:c5fa10860c010000c5fa1105eb616004',
    '0x2243720=c70526d1d9060000c03f909090:c5fa108684010000e813bcca03',
    '0x1df504d=c5f81105af913608:c5f81105ab913608',
    '0x22436ff=31c990909090:8b8e78010000',
    '0x2243715=31c990909090:8b8e78010000',
    '0x22436e9=31c990909090:8a8e7c010000',
    '0x224370a=31c990909090:8b8e80010000',
    '0x2243738=31c931d29090909090909090:8b8e800000008b96b8000000',
    '0x224375c=31c990909090:8b8e6c010000',
    '0x2243751=31c990909090:8b8ea8000000',
    '0x22436c7=31c990909090:8b8e94010000',
    '0x22436d5=31c990909090:8b8e90010000',
    '0x2243602=31c990:8b4e74',
    '0x5702764=39c09090:83797400',
    '0x5b830cf=b80001000090894604b89000000090894608:8b87a00100008946048b87a4010000894608',
    '0x5b83101=31c990909090:8b8fbc010000',
    '0x2243767=31c931d29090909090:8b4e608b96d0000000',
    '0x224361f=31c931d29090909090:8b4e708b9628010000',
    '0x2243639=31c090909090:8b86b0000000',
    '0x1a66060=41b90100000090:448b8f8c010000',
    '0x45f48b=9090909090909090:c5fa5f05457ab605',
    '0x5705b63=c705cb72dd0200000000:c705cb72dd0204000000',
    '0x97dc50=b90000000083f800:b90400000083f804',
    '0xcc146b=c70000004842:c7003d8d3043',
    '0x1ce8bb7=be0002000083fa03eb0d:be0004000083fa03770d',
    '0x5ad0b19=31c090909090:8b805c010000',
    '0x22436f4=31c990909090:8b8e54010000',
    '0x5ad0a73=31c990909090:8a8e50010000',
    '0x5ad0a87=31c090909090:8a8659010000',
    '0x5ad0a66=c5f857c090909090:c5fa1086bc000000',
    '0x5ad09fd=c5f857c090909090:c5fa1086c4010000',
    '0xcc1a8c=31c990:8b4868',
    '0x2243775=31c990909090:837e68030f9dc1'
)
$env:VICTORY_PATCH = $patch -join ','

$menuExe = "$destDir\rx580\modmenu\bin\Release\net8.0-windows\modmenu.exe"
if (Test-Path $menuExe) {
    Unblock-File -Path $menuExe -ErrorAction SilentlyContinue
    Start-Process $menuExe
}

Set-Location $exeDir
Write-Host "Launching Old Wolf v0.3.5..." -ForegroundColor Green
Write-Host "Executable: $foundExe" -ForegroundColor Green
Write-Host "Target:     $gameExe" -ForegroundColor Green
if ($EnableFG) {
    Write-Host "Frame Gen:  Enabled (${FgMultiplier}x on $FgDevice GPU)" -ForegroundColor Cyan
} else {
    Write-Host "Frame Gen:  Disabled" -ForegroundColor Yellow
}

$runArgs = @('run', '--execute', '--console', 'series-s', $gameExe)
& $foundExe @runArgs
