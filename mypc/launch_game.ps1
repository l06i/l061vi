Get-Process victory, modmenu -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

Get-ChildItem Env:VICTORY_* | ForEach-Object {
    if ($_.Name -match 'FG|LASTING|PIPEWAIT|AUDIO') {
        Remove-Item "Env:$($_.Name)" -ErrorAction SilentlyContinue
    }
}

$stateDir = "$env:LOCALAPPDATA\victory-rx580"
if (Test-Path $stateDir) {
    Remove-Item $stateDir -Recurse -Force -ErrorAction SilentlyContinue
}
New-Item -ItemType Directory -Force $stateDir | Out-Null

$destDir = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5-win-x64"
$zipPath = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5-win-x64.zip"
$url = "https://github.com/l06i/l061vi/releases/download/mypc-v0.3.5/OldWolf-mypc-v0.3.5-win-x64.zip"

$foundExe = $null
foreach ($p in @(
    "$destDir\target\release\victory.exe",
    "$destDir\victory.exe",
    "$PSScriptRoot\..\target\release\victory.exe",
    "$PSScriptRoot\..\victory.exe",
    ".\target\release\victory.exe",
    ".\victory.exe",
    "$env:USERPROFILE\Downloads\OldWolf-rx580-simo\victory.exe",
    "C:\Games\OldWolf\victory.exe"
)) {
    if (Test-Path $p) { $foundExe = (Resolve-Path $p).Path; break }
}

if (-not $foundExe) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    if (-not (Test-Path $zipPath) -or ((Get-Item $zipPath).Length -lt 10MB)) {
        Write-Host "Downloading Old Wolf v0.3.5..." -ForegroundColor Cyan
        Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing
    }
    if (-not (Test-Path $destDir)) {
        Write-Host "Extracting Old Wolf v0.3.5..." -ForegroundColor Cyan
        Expand-Archive -Path $zipPath -DestinationPath $destDir -Force
    }
    foreach ($cand in @(
        "$destDir\target\release\victory.exe",
        "$destDir\victory.exe"
    )) {
        if (Test-Path $cand) { $foundExe = (Resolve-Path $cand).Path; break }
    }
}

if (-not $foundExe) {
    Write-Host "ERROR: victory.exe not found." -ForegroundColor Red
    return
}

$exeDir = Split-Path $foundExe -Parent
$root = if (Test-Path "$PSScriptRoot\run_mypc.ps1") { (Resolve-Path "$PSScriptRoot\..").Path }
        elseif (Test-Path "$exeDir\..\..\rx580") { (Resolve-Path "$exeDir\..\..").Path }
        else { $destDir }

Get-ChildItem -Path $root -Filter "*.exe" -Recurse -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
Get-ChildItem -Path $root -Filter "*.dll" -Recurse -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue

$targetD3D12 = "$exeDir\D3D12"
if (-not (Test-Path "$targetD3D12\D3D12Core.dll") -and -not (Test-Path "$exeDir\D3D12Core.dll")) {
    $d3d12 = Get-ChildItem -Path "$env:USERPROFILE\Downloads", "C:\Games", $root -Filter "D3D12Core.dll" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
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

$skipDir = "$root\rx580\skip"
if (Test-Path $skipDir) {
    foreach ($bad in @('bvhskin', 'sptrace', 'sprays', 'spfilter', 'spinject')) {
        $f = "$skipDir\skip_$bad.txt"
        if (Test-Path $f) {
            Set-Content -Path $f -Value @() -Force
        }
    }
}

$skipFile = "$stateDir\skip.txt"
$safeSkips = @(
    '@audio=1',
    '@pipewait=50',
    '@nonlasting_wait=50',
    '@shade=0',
    '@veh_cut=3.0',
    '@small_cull=3.5',
    '@lod_scale=0.1',
    '@texmax=512',
    '%0'
)
if (Test-Path $skipDir) {
    foreach ($k in 'killfx', 'cableshadow', 'rt', 'farshadow', 'bloodcut', 'blooddecal', 'ptfxhit') {
        $f = "$skipDir\skip_$k.txt"
        if (Test-Path $f) { $safeSkips += Get-Content $f }
    }
}
Set-Content -Path $skipFile -Value $safeSkips -Force

$modMenuPath = "$stateDir\modmenu.json"
$menuObj = [PSCustomObject]@{
    Val = [PSCustomObject]@{
        veh = 4
        small = 4
        lod = 2
        texmax = 2
        shade = 0
        treeq = 0
        impq = 0
        audio = 1
    }
    Skip = [PSCustomObject]@{
        fog = $false
        cableshadow = $true
        fogvol = $true
        cloudbake = $true
        farshadow = $true
        rt = $true
        killfx = $true
        bloodcut = $true
        blooddecal = $true
        ptfxhit = $true
        sptrace = $false
        sprays = $false
        spfilter = $false
        spinject = $false
        probegather = $false
        probes = $false
        refl = $false
        dof = $false
        water = $false
        shadow = $false
        ao = $false
    }
    Rate = [PSCustomObject]@{}
    Done = @('bvhskin_removed_033', 'risky_off_032')
}
$menuObj | ConvertTo-Json -Depth 5 | Set-Content -Path $modMenuPath -Force

foreach ($sDir in @(
    "$env:LOCALAPPDATA\victory\data\7952987A\storage",
    "$env:LOCALAPPDATA\OldWolf\data-simo\7952987A\storage"
)) {
    $cfg = "$sDir\settings.xml"
    if (Test-Path $cfg) {
        Remove-Item $cfg -Force -ErrorAction SilentlyContinue
    }
}

$env:VICTORY_OUTPUT = "1280x720"
$env:VICTORY_RENDER_SCALE = "0.5"
$env:VICTORY_UPSCALER = "6"
$env:VICTORY_TITLE_AFFINITY = "0"
$env:VICTORY_CPU_PROFILE = "0"
$env:VICTORY_MAP_THREADS = "1"
$env:VICTORY_THIN_THREADS = "4"
$env:VICTORY_LAND_THREADS = "2"
$env:VICTORY_DSTORAGE_WORKERS = "2"
$env:VICTORY_DSTORAGE_FILE_READS = "2"
$env:VICTORY_DSTORAGE_STAGING_MB = "256"
$env:VICTORY_TEXTURE_POOL = "1"
$env:VICTORY_TEXTURE_OVERFLOW_L0 = "1"
$env:VICTORY_RESIDENCY = "1"
$env:VICTORY_L0_MAX_MB = "2048"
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
$env:VICTORY_SKIP_FILE = $skipFile
$env:VICTORY_SCRIPTHOOK = "1"

foreach ($shCand in @(
    "$root\scripthook",
    "$exeDir\..\scripthook",
    "$exeDir\scripthook",
    "$destDir\scripthook",
    "$gameDir\scripthook",
    "$gameDir\..\scripthook"
)) {
    if (Test-Path "$shCand\shvi\shvi_core.dll") {
        $env:VICTORY_SCRIPTHOOK_DIR = (Resolve-Path $shCand).Path
        break
    }
}

$menuCand = $null
foreach ($mPath in @(
    "$root\rx580\modmenu\bin\Release\net8.0-windows\modmenu.exe",
    "$destDir\rx580\modmenu\bin\Release\net8.0-windows\modmenu.exe",
    "$exeDir\..\..\rx580\modmenu\bin\Release\net8.0-windows\modmenu.exe",
    "$exeDir\modmenu.exe",
    "$root\modmenu.exe"
)) {
    if (Test-Path $mPath) {
        $menuCand = (Resolve-Path $mPath).Path
        break
    }
}
if ($menuCand -and -not (Get-Process modmenu -ErrorAction SilentlyContinue)) {
    Unblock-File -Path $menuCand -ErrorAction SilentlyContinue
    Start-Process $menuCand
}

$runScript = if (Test-Path "$root\mypc\run_mypc.ps1") { "$root\mypc\run_mypc.ps1" }
             elseif (Test-Path "$PSScriptRoot\run_mypc.ps1") { "$PSScriptRoot\run_mypc.ps1" }
             else { ".\mypc\run_mypc.ps1" }

$profileJson = if (Test-Path "$root\mypc\profiles\rx570-4gb.json") { "$root\mypc\profiles\rx570-4gb.json" }
               elseif (Test-Path "$PSScriptRoot\profiles\rx570-4gb.json") { "$PSScriptRoot\profiles\rx570-4gb.json" }
               else { ".\mypc\profiles\rx570-4gb.json" }

if (Test-Path $profileJson) {
    $pObj = [PSCustomObject]@{
        notes = "RX 570 4 GB + Xeon E5-2680 v4 (14c/28t) + 12 GB RAM. Ultimate performance profile for Old Wolf v0.3.5 with low CPU overhead."
        OUTPUT = "1280x720"
        RENDER_SCALE = "0.5"
        UPSCALER = "6"
        TITLE_AFFINITY = "0"
        CPU_PROFILE = "0"
        MAP_THREADS = "1"
        THIN_THREADS = "4"
        LAND_THREADS = "2"
        DSTORAGE_WORKERS = "2"
        DSTORAGE_FILE_READS = "2"
        DSTORAGE_STAGING_MB = "256"
        SCRIPTHOOK = "1"
        VRAM_4GB_GUARD = "1"
        TABLES_FAST = "1"
        PLACED_BUF_FAST = "1"
        CLAMP_FITS = "1"
        HALF_SHADOW = "1"
        VRS_TIER1 = "1"
        AMBIENT_FAST = "1"
        COMING_AT_SUBMIT = "1"
        STREAM_LOW = "1"
        TEX_HASH_ONCE = "1"
        TEX_TURN_SPREAD = "1"
        SWEEP_CURSOR_FIX = "1"
        TRIM_BACKOFF = "1"
        FLOOR_GLOSS_FIX = "1"
        AMBIENT_SAFE = "1"
        UI_PLANE_FALLBACK = "1"
        TEXTURE_DROP_MIPS = "1"
    }
    $pObj | ConvertTo-Json -Depth 5 | Set-Content -Path $profileJson -Force
}

if (Test-Path $runScript) {
    $c = Get-Content $runScript -Raw
    $c = $c -replace "'bvhskin',?\s*", ""
    $c = $c -replace "'sptrace',?\s*", ""
    $c = $c -replace "'sprays',?\s*", ""
    $c = $c -replace "'spfilter',?\s*", ""
    $c = $c -replace "'spinject',?\s*", ""
    $c = $c -replace "\{\s*1024\s*\}", "{ 512 }"
    $c = $c -replace "-and \$_ -notmatch '\^@\(small_cull\|lod_scale\|veh_cut\)='", ""
    $c = $c -replace '\$preamble = @\(\)', '$preamble = @("@audio=1", "@pipewait=50", "@nonlasting_wait=50", "@shade=0", "@veh_cut=3.0", "@small_cull=3.5", "@lod_scale=0.1")'
    Set-Content -Path $runScript -Value $c -Force
}

Set-Location $root
Write-Host "Launching Old Wolf v0.3.5..." -ForegroundColor Green
Write-Host "Binary: $foundExe" -ForegroundColor Green
Write-Host "Game:   $gameDir" -ForegroundColor Green

if (Test-Path $runScript) {
    & $runScript -GameDir $gameDir -Profile $profileJson -Exe $foundExe -SkipPreset balanced -RenderScale 0.5 -UnlockTitleThreads -NoCpuProfile -NoWatchdog -Sound
} else {
    $gameExe = if (Test-Path "$gameDir\game_scarlett_master.exe") { "$gameDir\game_scarlett_master.exe" } else { $gameDir }
    Set-Location $exeDir
    & $foundExe run --execute --console series-s $gameExe
}
