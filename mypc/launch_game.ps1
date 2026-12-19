$destDir = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5.1-win-x64"
$zipPath = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5.1-win-x64.zip"
$url = "https://github.com/l06i/l061vi/releases/download/mypc-v0.3.5.1/OldWolf-mypc-v0.3.5.1-win-x64.zip"

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if (-not (Test-Path $destDir)) {
    if (-not (Test-Path $zipPath) -or ((Get-Item $zipPath).Length -lt 10MB)) {
        Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing
    }
    Expand-Archive -Path $zipPath -DestinationPath $destDir -Force
}

$oldFolder = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.1.0-win-x64"
if (Test-Path $oldFolder) {
    Get-ChildItem -Path $oldFolder -Filter "D3D12*" -Recurse | ForEach-Object {
        $rel = $_.FullName.Substring($oldFolder.Length)
        $target = "$destDir$rel"
        $targetParent = Split-Path -Parent $target
        if (-not (Test-Path $targetParent)) { New-Item -ItemType Directory -Force $targetParent | Out-Null }
        if (-not (Test-Path $target)) { Copy-Item $_.FullName $target -Force }
    }
}

$targetD3D12 = "$destDir\target\release\D3D12"
if (-not (Test-Path "$targetD3D12\D3D12Core.dll")) {
    $d3d12 = Get-ChildItem -Path "$env:USERPROFILE\Downloads", "C:\Games" -Filter "D3D12Core.dll" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($d3d12) {
        New-Item -ItemType Directory -Force $targetD3D12 | Out-Null
        Copy-Item (Split-Path $d3d12.FullName -Parent)\* $targetD3D12 -Recurse -Force
    }
}
Get-ChildItem -Path $destDir -Filter "*.exe" -Recurse -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
Get-ChildItem -Path $destDir -Filter "*.dll" -Recurse -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue

$targetRun = "$destDir\mypc\run_mypc.ps1"
if (Test-Path $targetRun) {
    $c = Get-Content $targetRun -Raw
    $c = $c -replace "'bvhskin',?\s*", ""
    Set-Content -Path $targetRun -Value $c -Force
}

$prof = "$destDir\mypc\profiles\rx570-4gb.json"
New-Item -ItemType Directory -Force (Split-Path $prof -Parent) | Out-Null
if (-not (Test-Path $prof)) {
    @'
{
  "OUTPUT": "1280x720",
  "VRAM_4GB_GUARD": "1",
  "TABLES_FAST": "1",
  "PLACED_BUF_FAST": "1",
  "CLAMP_FITS": "1",
  "HALF_SHADOW": "1",
  "VRS_TIER1": "1",
  "AMBIENT_FAST": "1",
  "COMING_AT_SUBMIT": "1",
  "STREAM_LOW": "1",
  "TEX_HASH_ONCE": "1",
  "TEX_TURN_SPREAD": "1",
  "SWEEP_CURSOR_FIX": "1",
  "TRIM_BACKOFF": "1",
  "FLOOR_GLOSS_FIX": "1",
  "AMBIENT_SAFE": "1",
  "UI_PLANE_FALLBACK": "1"
}
'@ | Set-Content -Path $prof -Force
}

$storageDirs = @(
    "$env:LOCALAPPDATA\victory\data\7952987A\storage",
    "$env:LOCALAPPDATA\OldWolf\data-simo\7952987A\storage"
)
foreach ($sDir in $storageDirs) {
    New-Item -ItemType Directory -Force $sDir | Out-Null
    $cfg = "$sDir\settings.xml"
    if (Test-Path $cfg) { (Get-Item $cfg).IsReadOnly = $false }
    @'
<?xml version="1.0" encoding="UTF-8"?>
<Settings>
  <video>
    <CityDensity value="0.000000" />
    <PedVarietyMultiplier value="0.000000" />
    <VehicleVarietyMultiplier value="0.000000" />
    <VehicleDensityMultiplier value="0.000000" />
    <PedDensityMultiplier value="0.000000" />
    <PedDensity value="0.000000" />
    <VehicleDensity value="0.000000" />
  </video>
  <graphics>
    <CityDensity value="0.000000" />
    <PedVarietyMultiplier value="0.000000" />
    <VehicleVarietyMultiplier value="0.000000" />
    <VehicleDensityMultiplier value="0.000000" />
    <PedDensityMultiplier value="0.000000" />
    <PedDensity value="0.000000" />
    <VehicleDensity value="0.000000" />
    <LodScale value="0.100000" />
  </graphics>
</Settings>
'@ | Set-Content -Path $cfg -Force
}

$dir = "$env:LOCALAPPDATA\victory-rx580"
New-Item -ItemType Directory -Force $dir | Out-Null
$skip = "$dir\skip.txt"
if (Test-Path $skip) { (Get-Item $skip).IsReadOnly = $false }

$safeSkips = @(
    '@texmax=512',
    '@veh_cut=3.0',
    '@small_cull=3.5',
    '@lod_scale=0.1',
    '@shade=0',
    '@pipewait=50',
    '@nonlasting_wait=50',
    '%0'
)
$skipDir = "$destDir\rx580\skip"
if (Test-Path $skipDir) {
    foreach ($k in 'sptrace', 'sprays', 'spfilter', 'spinject', 'killfx', 'cableshadow') {
        $f = "$skipDir\skip_$k.txt"
        if (Test-Path $f) { $safeSkips += Get-Content $f }
    }
}
Set-Content -Path $skip -Value $safeSkips -Force

$modMenuPath = "$dir\modmenu.json"
if (Test-Path $modMenuPath) { (Get-Item $modMenuPath).IsReadOnly = $false }
$menuObj = [PSCustomObject]@{
    Val = [PSCustomObject]@{
        w_vehicles = 0
        w_objects = 0
        w_skyline = 0
        w_lights = 0
        w_groupb = 0
        w_groupd = 0
        w_groupe = 0
        veh = 5
        small = 5
        lod = 1
        texmax = 2
        shade = 0
        treeq = 0
        impq = 0
    }
    Skip = [PSCustomObject]@{
        fog = $false
        cableshadow = $true
        fogvol = $false
        cloudbake = $false
        farshadow = $false
        rt = $false
        killfx = $true
        sptrace = $true
        sprays = $true
        spfilter = $true
        spinject = $true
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

$menuExe = "$destDir\rx580\modmenu\bin\Release\net8.0-windows\modmenu.exe"
if (Test-Path $menuExe) {
    Unblock-File -Path $menuExe -ErrorAction SilentlyContinue
    Start-Process $menuExe
}

Set-Location $destDir
Remove-Item Env:VICTORY_IGPU_FG -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_IGPU_FG_DEVICE -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_LASTING_WAIT_MS -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_RENDER_SCALE -ErrorAction SilentlyContinue

$env:VICTORY_DSTORAGE_STAGING_MB = "256"
$env:VICTORY_DSTORAGE_FILE_READS = "8"
$env:VICTORY_DSTORAGE_WORKERS = "8"
$env:VICTORY_MAP_THREADS = "8"
$env:VICTORY_TEXTURE_DROP_MIPS = "1"
$env:VICTORY_OUTPUT = "1280x720"
$env:VICTORY_UPSCALER = "6"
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

& .\mypc\run_mypc.ps1 -GameDir "F:\Games\Grand Theft Auto VI\game" -Profile .\mypc\profiles\rx570-4gb.json -NoWatchdog
