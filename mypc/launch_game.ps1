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

$dir = "$env:LOCALAPPDATA\victory-rx580"
New-Item -ItemType Directory -Force $dir | Out-Null
$skip = "$dir\skip.txt"
$bvhBad = '^(023439f44041b689|1a77e876755eff12|207bf7d2f14a87e6|2cb480030989538a|3cf39f4495b908d0|409e2cddc90b6d0d|4518151afe8c6c09|60b09004fef7f2f1|64fe9fa3cb71d57f|6b39336022e5e663|71ab19b0a4669299|75bd00da58a1615c|77edaab306206e9a|81dc252c4d183e30|822e62ded676ef45|827b309e779552d7|82a2ad6d07417d36|878933b499cfa14d|8f9eb68d0c6dd5cf|904e7a51e3fab26c|90a0692af4320129|952fd529dd779b27|96d1ef386a0ddcfb|9db486cee396e315|9ffcaff533995118|a567b9ef845fb680|aff8936db59182b7|b5a672a450b321e2|b8e420aac4197681|c7213dc64c67638b|c7aef9c89f12051f|c968414adaaeb93d|ca2c77616107b128|cb90a66c7fe122aa|cd34b8dd52ee5c0c|ced45910ad577dcb|d28b4922384831fe|d3022ba8427bc72c|dd24ff46af3ae6ee|e06a21f3cea46973|f16876929fa64f9f)$'
$lines = if (Test-Path $skip) { @(Get-Content $skip | Where-Object { $_ -notmatch '^@(texmax|fg|fg_min_fps|veh_cut|small_cull|lod_scale)=' -and $_.Trim() -notmatch $bvhBad }) } else { @() }
Set-Content $skip (@('@texmax=1024') + $lines)

$modMenuPath = "$dir\modmenu.json"
$menuObj = if (Test-Path $modMenuPath) { Get-Content $modMenuPath -Raw | ConvertFrom-Json } else { [PSCustomObject]@{} }
if (-not $menuObj.Val) { $menuObj | Add-Member -NotePropertyName Val -NotePropertyValue ([PSCustomObject]@{}) -ErrorAction SilentlyContinue }
if (-not $menuObj.Done) { $menuObj | Add-Member -NotePropertyName Done -NotePropertyValue @() -ErrorAction SilentlyContinue }
$menuObj.Val | Add-Member -NotePropertyName w_vehicles -NotePropertyValue 0 -Force
$menuObj.Val | Add-Member -NotePropertyName w_objects -NotePropertyValue 0 -Force
$menuObj.Val | Add-Member -NotePropertyName w_skyline -NotePropertyValue 0 -Force
$menuObj.Val | Add-Member -NotePropertyName w_lights -NotePropertyValue 0 -Force
$menuObj.Val | Add-Member -NotePropertyName w_groupb -NotePropertyValue 0 -Force
$menuObj.Val | Add-Member -NotePropertyName w_groupd -NotePropertyValue 0 -Force
$menuObj.Val | Add-Member -NotePropertyName w_groupe -NotePropertyValue 0 -Force
if ($menuObj.Done -notcontains 'bvhskin_removed_033') { $menuObj.Done = @($menuObj.Done) + 'bvhskin_removed_033' }
$menuObj | ConvertTo-Json -Depth 5 | Set-Content $modMenuPath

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
& .\mypc\run_mypc.ps1 -GameDir "F:\Games\Grand Theft Auto VI\game" -Profile .\mypc\profiles\rx570-4gb.json -SkipPreset aggressive -NoWatchdog
