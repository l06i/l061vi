$destDir = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5.1-win-x64"
$zipPath = "$env:USERPROFILE\Downloads\OldWolf-mypc-v0.3.5.1-win-x64.zip"
$url = "https://github.com/l06i/l061vi/releases/download/mypc-v0.3.5.1/OldWolf-mypc-v0.3.5.1-win-x64.zip"

if (-not (Test-Path $destDir)) {
    if (-not (Test-Path $zipPath)) {
        Invoke-WebRequest -Uri $url -OutFile $zipPath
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

$targetRun = "$destDir\mypc\run_mypc.ps1"
if (Test-Path $targetRun) {
    $c = Get-Content $targetRun -Raw
    $c = $c -replace "'bvhskin',?\s*", ""
    $c = $c -replace "@small_cull=7\.0", ""
    $c = $c -replace "@lod_scale=0\.05", ""
    Set-Content -Path $targetRun -Value $c -Force
}

$storageDirs = @(
    "$env:LOCALAPPDATA\victory\data\7952987A\storage",
    "$env:LOCALAPPDATA\OldWolf\data-simo\7952987A\storage"
)
foreach ($dir in $storageDirs) {
    New-Item -ItemType Directory -Force $dir | Out-Null
    $cfg = "$dir\settings.xml"
    if (-not (Test-Path $cfg)) {
        @'
<?xml version="1.0" encoding="UTF-8"?>
<Settings>
  <video>
    <CityDensity value="0.000000" />
    <PedVarietyMultiplier value="0.000000" />
    <VehicleVarietyMultiplier value="0.000000" />
  </video>
  <graphics>
    <CityDensity value="0.000000" />
    <PedVarietyMultiplier value="0.000000" />
    <VehicleVarietyMultiplier value="0.000000" />
    <LodScale value="0.000000" />
  </graphics>
</Settings>
'@ | Set-Content $cfg
    } else {
        [xml]$xml = Get-Content $cfg -Raw
        foreach ($tag in 'CityDensity', 'PedVarietyMultiplier', 'VehicleVarietyMultiplier', 'LodScale') {
            $nodes = $xml.SelectNodes("//$tag")
            if ($nodes) {
                foreach ($node in $nodes) { $node.value = '0.000000' }
            }
        }
        $xml.Save($cfg)
    }
}

$stateDir = "$env:LOCALAPPDATA\victory-rx580"
New-Item -ItemType Directory -Force $stateDir | Out-Null

$skipFile = "$stateDir\skip.txt"
$safeSkips = @(
    '@texmax=1024',
    '@veh_cut=4.0',
    '@lod_scale=1.0',
    '@small_cull=0.0',
    '%0'
)
foreach ($k in 'sptrace', 'sprays', 'spfilter', 'spinject', 'killfx') {
    $f = "$destDir\rx580\skip\skip_$k.txt"
    if (Test-Path $f) { $safeSkips += Get-Content $f }
}
Set-Content -Path $skipFile -Value $safeSkips -Force

$modMenuPath = "$stateDir\modmenu.json"
$menuObj = [PSCustomObject]@{
    Val = [PSCustomObject]@{
        w_vehicles = 0
        w_objects = 0
        w_skyline = 0
        w_lights = 0
        w_groupb = 0
        w_groupd = 0
        w_groupe = 0
    }
    Skip = [PSCustomObject]@{
        sptrace = $true
        sprays = $true
        spfilter = $true
        spinject = $true
        killfx = $true
    }
    Rate = [PSCustomObject]@{}
    Done = @('bvhskin_removed_033')
}
$menuObj | ConvertTo-Json -Depth 5 | Set-Content -Path $modMenuPath -Force

Set-Location $destDir
Remove-Item Env:VICTORY_IGPU_FG -ErrorAction SilentlyContinue
Remove-Item Env:VICTORY_IGPU_FG_DEVICE -ErrorAction SilentlyContinue
$env:VICTORY_DSTORAGE_STAGING_MB = "256"
$env:VICTORY_DSTORAGE_FILE_READS = "8"
$env:VICTORY_DSTORAGE_WORKERS = "8"
$env:VICTORY_MAP_THREADS = "8"
$env:VICTORY_TEXTURE_DROP_MIPS = "1"
$env:VICTORY_OUTPUT = "1280x720"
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
& .\mypc\run_mypc.ps1 -GameDir "F:\Games\Grand Theft Auto VI\game" -Profile .\mypc\profiles\rx570-4gb.json -KeepQuality -NoWatchdog
