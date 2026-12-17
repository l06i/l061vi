# MyPC profile for the Old Wolf / VIctory GTA VI runtime.
#
# Detects your PC (GPU + VRAM, CPU cores, hybrid or not, RAM, page file) and
# sets the VICTORY_* knobs for it, then starts the game like rx580\run_rx580.ps1
# does. Run from the repo root, NOT as administrator (an elevated session has
# its own driver shader cache):
#
#   .\mypc\run_mypc.ps1 -GameDir D:\path\to\game
#   .\mypc\run_mypc.ps1 -GameDir D:\path\to\game -DryRun    (show detection + plan)
#   .\mypc\run_mypc.ps1 -GameDir D:\path\to\game -Output 1280x720 -RenderScale 0.5
#   .\mypc\run_mypc.ps1 -GameDir D:\path\to\game -Output 854x480       (true 480p window, experimental)
#   .\mypc\run_mypc.ps1 -GameDir D:\path\to\game -UnlockTitleThreads   (off the console's 8-core mask)
#   .\mypc\run_mypc.ps1 -GameDir D:\path\to\game -Profile mypc\profiles\rx570-4gb.json -SkipPreset balanced
#
# -Profile <json> merges knob overrides (keys are VICTORY knob names without the
# prefix) on top of the auto-picked settings; -SkipPreset conservative|balanced|
# aggressive rewrites the render-pass skip file from the rx580\skip lists
# (-ResetSkips restores the stock first-run set). See mypc\OPTIMIZATIONS.md.
#
# Many-thread CPUs (12+ logical) get VICTORY_CPU_PROFILE=1: the runtime's own
# thread-count scaling (thin/land/map/wide/under/view/dstorage workers). Pass
# -NoCpuProfile to hand-pin THIN_THREADS etc. instead.
#
# The quality byte patches and the skip lists are the ones tested by
# rx580\run_rx580.ps1 (they are tied to game build 1.0.2.x - when you update
# this fork, diff that script and re-verify the patch addresses).
#
# See mypc\OPTIMIZATIONS.md for what every knob does and how to A/B it.

param(
    [Parameter(Mandatory)][string]$GameDir,
    [string]$Exe = "$PSScriptRoot\..\target\release\victory.exe",
    [string]$Output = '',          # '' = auto: 1280x720 below 6 GB VRAM, else 1920x1080
    [string]$RenderScale = '',     # '' = auto: 1.0 at 10 GB+ VRAM, else the title's 2/3
    [string]$FidelityFxDir = '',   # FidelityFX SDK dir; also sets VICTORY_UPSCALER=7
    [switch]$Sound,                # audio decoding is off by default (like stock)
    [switch]$SunShadow,            # sun shadows are off by default (like stock)
    [switch]$KeepQuality,          # no LOD / shadow / effect cuts
    [int]$Fg = 0,                  # 2 or 3: frame generation (2x or 3x; runs on same GPU or iGPU)
    [ValidateSet('', 'same', 'igpu')][string]$FgDevice = '', # 'same' = primary GPU (RX 570), 'igpu' = secondary Intel GPU
    [int]$TexMax = 0,              # max texture dimension in pixels (e.g. 1024, 512); 0 = auto (1024 on low tier)
    [switch]$NoMenu,               # do not start the mod menu (Numpad 0 shows it)
    [double]$MaxGB = -1,           # -1 = auto from RAM; game is closed above this private memory
    [double]$MinFreeGB = -1,       # -1 = auto: 0.3 below 16 GB RAM, else 1.5; watchdog closes under this free RAM
    [switch]$NoWatchdog,           # disable the memory watchdog entirely
    [switch]$NoHybridPinning,      # never set VICTORY_PLACE_APART (hybrid CPUs)
    [switch]$UnlockTitleThreads,   # VICTORY_TITLE_AFFINITY=0: let the title's threads off the console's
                                   # 8-core affinity mask and float over every logical core (A/B it)
    [switch]$NoCpuProfile,         # never use the runtime's own VICTORY_CPU_PROFILE=1 thread scaling
    [string]$Profile = '',         # JSON file with knob overrides (keys = VICTORY knob names, no prefix)
    [ValidateSet('', 'conservative', 'balanced', 'aggressive')][string]$SkipPreset = '',
    [switch]$ResetSkips,           # restore the stock first-run skip set
    [switch]$FpsLog,               # VICTORY_FPS_LOG: JSONL telemetry (~4 lines/s, needs the HUD
                                   # visible; F3 toggles it) for .\mypc\summarize.ps1
    [ValidateSet('', 'on', 'off')][string]$Npcs = '',
                                   # off: hide pedestrian rendering via mypc\skip\skip_npcs.txt
                                   # (they keep being simulated; see that file for how to fill it)
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
function Say($text) { Write-Host $text }
function Warn($text) { Write-Host "  [!] $text" -ForegroundColor Yellow }

# ---------------------------------------------------------------- detection --

Say "== detecting hardware =="

$gpus = @()
$regVram = @{}
$class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
Get-ChildItem $class -ErrorAction SilentlyContinue | ForEach-Object {
    $p = $_.GetValue('DriverDesc')
    $qw = $_.GetValue('HardwareInformation.qwMemorySize')
    if ($p -and $qw) { $regVram[$p] = [math]::Round($qw / 1GB, 1) }
}
foreach ($g in (Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)) {
    if (-not $g.Name -or $g.Name -match 'Basic Display|Remote Display|Paravirtual|Microsoft Basic') { continue }
    $vram = $null
    if ($regVram.ContainsKey($g.Name)) { $vram = $regVram[$g.Name] }
    elseif ($g.AdapterRAM) {
        # AdapterRAM is a uint32: wrong for cards over 4 GB, so only trust it below that.
        if ($g.AdapterRAM -lt 4GB) { $vram = [math]::Round($g.AdapterRAM / 1GB, 1) }
    }
    $gpus += [pscustomobject]@{ Name = $g.Name; VramGB = $vram }
}
$smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
if ($smi) {
    try {
        $smiOut = & nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits 2>$null
        foreach ($line in @($smiOut)) {
            $parts = "$line".Split(',')
            if ($parts.Count -ge 2) {
                $name = $parts[0].Trim()
                $mb = 0
                if ([int]::TryParse($parts[1].Trim(), [ref]$mb)) {
                    $hit = $false
                    foreach ($e in $gpus) { if ($e.Name -eq $name) { $e.VramGB = [math]::Round($mb / 1024, 1); $hit = $true } }
                    if (-not $hit) { $gpus += [pscustomobject]@{ Name = $name; VramGB = [math]::Round($mb / 1024, 1) } }
                }
            }
        }
    } catch { }
}
if ($gpus.Count -eq 0) { throw 'no GPU detected - is this Windows with a display adapter?' }

$isIGpuName = 'UHD Graphics|HD Graphics|Iris|Intel.*Graphics|Radeon\(TM\) Graphics|Vega \d Graphics|ApU'
$dgpu = $gpus | Where-Object { $_.Name -notmatch $isIGpuName } | Sort-Object -Property VramGB -Descending
$gpu = if ($dgpu) { $dgpu | Select-Object -First 1 } else { $gpus | Select-Object -First 1 }
$gpuIsIGpu = (-not $dgpu) -or ($gpu.Name -match $isIGpuName)

$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
if (-not $cpu) { $cpu = [pscustomobject]@{ Name = 'unknown CPU'; NumberOfCores = 0; NumberOfLogicalProcessors = 0 } }
$cores = [int]$cpu.NumberOfCores
$logical = [int]$cpu.NumberOfLogicalProcessors
$hybrid = ("$($cpu.Name)" -match 'i[3579]-1[2-9]\d{2}') -or ("$($cpu.Name)" -match 'Core\s*Ultra')
$ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 0)
$pageFileAuto = [bool](Get-CimInstance Win32_ComputerSystem).AutomaticManagedPagefile
$pf = Get-CimInstance Win32_PageFileUsage -ErrorAction SilentlyContinue
$pageFileGB = if ($pf) { [math]::Round((($pf | Measure-Object AllocatedBaseSize -Sum).Sum) / 1024, 1) } else { 0 }

Say ("  GPU : {0}" -f $gpu.Name)
if ($gpuIsIGpu) { Say "        (integrated - no dedicated VRAM, expect heavy sharing)" }
if ($gpu.VramGB) { Say ("  VRAM: {0} GB" -f $gpu.VramGB) }
Say ("  CPU : {0} ({1} cores / {2} threads{3})" -f "$($cpu.Name)".Trim(), $cores, $logical, $(if ($hybrid) { ', hybrid P+E' } else { '' }))
Say ("  RAM : {0} GB, page file {1}" -f $ramGB, $(if ($pageFileAuto) { 'system managed' } else { "$pageFileGB GB fixed" }))

# VRAM: prefer nvidia-smi/registry, else assume 8 if unknown on a dGPU (never guess above 8)
$vramGB = if ($gpu.VramGB) { [double]$gpu.VramGB } elseif ($gpuIsIGpu) { 0.0 } else { 8.0 }

# ------------------------------------------------------------------- tier ----

$tier = 'igpu'
if (-not $gpuIsIGpu) {
    if ($vramGB -lt 6) { $tier = 'low' }
    elseif ($vramGB -lt 10) { $tier = 'mid' }   # the stock RX 580 8 GB profile
    else { $tier = 'high' }
}
Say ("  tier: {0} (VRAM rule: <6 GB low, 6-10 GB mid, 10 GB+ high)" -f $tier)

# ---------------------------------------------------------------- settings --

if (-not $Output) { $Output = if ($tier -eq 'igpu' -or $tier -eq 'low') { '1280x720' } else { '1920x1080' } }
if (-not $RenderScale) { $RenderScale = if ($tier -eq 'high') { '1.0' } else { '' } }  # '' = the title's own 2/3

# Same list the runtime accepts (crates/victory-loader/src/resolution.rs MODES):
# the title's five display modes.
$supportedOutputs = '1280x720', '1664x936', '1920x1080', '2560x1440', '3840x2160'
if ($supportedOutputs -notcontains $Output) {
    Warn "VICTORY_OUTPUT=$Output is not a supported mode ($($supportedOutputs -join ', ')); the runtime will ignore it and the game keeps its own size"
}

# L0 cap: about half the VRAM may spill into shared system memory (clamped 1-6 GB).
$l0MaxMB = [math]::Min(6144, [math]::Max(1024, [math]::Round($vramGB * 512)))

if ($MaxGB -lt 0) {
    $MaxGB = if ($ramGB -le 32) { 27 } elseif ($ramGB -le 48) { 34 } else { 40 }
}
if ($MinFreeGB -lt 0) {
    $MinFreeGB = if ($ramGB -lt 16) { 0 } else { 1.5 }
}
$limitedResidency = ($ramGB -le 32)

# On a many-thread CPU the runtime's own scaled profile beats hand-picked counts:
# VICTORY_CPU_PROFILE=1 derives thin/land/map/wide/under/view/dstorage worker counts
# from the thread count (crates/victory-gpu/src/cores.rs; 17+ threads: thin 8, land 4,
# map 8, wide 6, under 6, view 6/4, dstorage 8). Explicit VICTORY_*_THREADS env vars
# would override its fields, so on the profile path we set none of them.
$useCpuProfile = ($logical -ge 12) -and -not $NoCpuProfile

$settings = @{
    OUTPUT = $Output; UPSCALER = $(if ($FidelityFxDir) { '7' } else { '6' }); PANEL = '1'; AMBIENT = '1'; AMBIENT_FLOOR = '0.15'; SKIP_CLEAR = '1'; SKIP_MOVIES = '1'; PROCESS_PRIORITY = 'normal'
    # texture / VRAM management
    RESIDENCY = '1'; TEXTURE_POOL = '1'; LEVELS_ON_DEMAND = '0'; POOL_BLOCK_MB = '16'
    POOL_SPARE_BLOCKS = '4'; POOL_STAGING_BLOCKS = '2'; RIPE_BLOCKS = '2'; TEXTURE_KEEP = '2'; TEXTURE_OVERFLOW_L0 = '1'
    L0_MAX_MB = "$l0MaxMB"; CARD_ROOM_FOR_TARGETS_MB = '384'; CARD_ROOM_FOR_BUFFERS = '0'; CARD_BUFFERS_MIN_MB = '1'
    BAKE_TEXTURES_MS = '8000'; TEXTURE_NO_WAIT = '1'
    # submission (values as tested in rx580\run_rx580.ps1)
    RELAY = '1'; CARD_STEPS = '2'; FILL_TITLE = '1'; WIDE_BACK = '1'; CARD_REHASH_RUNS = '1'; JOIN_COPIES = '1'
    INDIRECT_WINDOW = '1'; RELAY_COPY = '1'; PLACED_ORDER = '1'; INDIRECT_BATCH = '2'; MESH_BATCH = '8'; MESH_SLOT_MB = '32'; JOIN_PARTS = '16'
    CARD_AWAKE = '0'
    # CPU
    TITLE_HIGHEST = '-1'; THIN = '1'; PIPELINE_BOOK = '1'
    # Old Wolf v0.3.5 enhancements
    TABLES_FAST = '1'; PLACED_BUF_FAST = '1'; CLAMP_FITS = '1'; HALF_SHADOW = '1'; VRS_TIER1 = '1'
    AMBIENT_FAST = '1'; COMING_AT_SUBMIT = '1'; STREAM_LOW = '1'; TEX_HASH_ONCE = '1'; TEX_TURN_SPREAD = '1'
    SWEEP_CURSOR_FIX = '1'; TRIM_BACKOFF = '1'; FLOOR_GLOSS_FIX = '1'; AMBIENT_SAFE = '1'; UI_PLANE_FALLBACK = '1'
    # DirectStorage / World Streaming (fast driving & area transitions)
    DSTORAGE_STAGING_MB = '256'; DSTORAGE_FILE_READS = '8'; DSTORAGE_WORKERS = '8'; MAP_THREADS = '8'
}
if ($vramGB -le 4.5) { $settings.VRAM_4GB_GUARD = '1' }
if ($useCpuProfile) {
    $settings.CPU_PROFILE = '1'   # the profile owns THIN/LAND/MAP/WIDE/UNDER/VIEW/DSTORAGE threads
} else {
    $thinThreads = [math]::Min(8, [math]::Max(2, $logical - 2))
    $landThreads = if ($logical -ge 12) { 3 } else { 2 }
    $settings.THIN_THREADS = "$thinThreads"
    $settings.LAND_THREADS = "$landThreads"
    # MAP_THREADS unset = adaptive ("by how much there is to map"); pinned to 1 only on small CPUs.
    if ($logical -lt 8) { $settings.MAP_THREADS = '1' }
}
if ($limitedResidency) { $settings.RESIDENCY_LIMITED = '1' }
if ($hybrid -and -not $NoHybridPinning) { $settings.PLACE_APART = '1' }  # victory-list helpers to E-cores; A/B it
if ($RenderScale) { $settings.RENDER_SCALE = $RenderScale }

# Profile overrides on top of everything auto-picked (keys are knob names, no prefix).
$profileKeys = @()
if ($Profile) {
    $resolved = $Profile
    if (-not (Test-Path $resolved -PathType Leaf)) {
        $candidates = @(
            (Join-Path $PSScriptRoot $Profile),
            (Join-Path $PSScriptRoot "profiles\$Profile"),
            (Join-Path $PSScriptRoot "profiles\$Profile.json"),
            (Join-Path (Join-Path $PSScriptRoot '..') $Profile),
            (Join-Path (Join-Path $PSScriptRoot '..') "mypc\profiles\$Profile"),
            (Join-Path (Join-Path $PSScriptRoot '..') "mypc\profiles\$Profile.json")
        )
        foreach ($c in $candidates) {
            if (Test-Path $c -PathType Leaf) { $resolved = $c; break }
        }
    }
    if (Test-Path $resolved -PathType Container) { throw "-Profile '$resolved' is a directory - pass the .json file (e.g. mypc\profiles\rx570-4gb.json)" }
    if (-not (Test-Path $resolved -PathType Leaf)) { throw "no profile file: $Profile (searched current dir, $PSScriptRoot and $PSScriptRoot\profiles)" }
    $Profile = $resolved
    $prof = Get-Content $Profile -Raw | ConvertFrom-Json
    if ($prof.notes) { Say ("  profile notes: {0}" -f $prof.notes) }
    foreach ($p in $prof.PSObject.Properties) {
        $k = $p.Name
        if ($k -eq 'notes' -or $k.StartsWith('_')) { continue }
        if ($k -notmatch '^[A-Za-z0-9_]+$') { Warn "profile key '$k' skipped (expected knob names like OUTPUT, L0_MAX_MB)"; continue }
        $settings[$k.ToUpperInvariant()] = [string]$p.Value
        $profileKeys += $k.ToUpperInvariant()
    }
    Say ("  profile overrides: {0}" -f ($profileKeys -join ', '))
}

foreach ($k in $settings.Keys) { Set-Item "Env:VICTORY_$k" $settings[$k] }
if (-not $Sound) { $env:VICTORY_AUDIO = 'off' }
if ($Fg -ge 2) {
    $env:VICTORY_IGPU_FG = "$Fg"
    if ($FgDevice) {
        $env:VICTORY_IGPU_FG_DEVICE = $FgDevice
    } elseif (-not $env:VICTORY_IGPU_FG_DEVICE) {
        $env:VICTORY_IGPU_FG_DEVICE = 'same'
    }
}
if ($FidelityFxDir) { $env:VICTORY_FIDELITYFX_DIR = $FidelityFxDir }
if ($UnlockTitleThreads) { $env:VICTORY_TITLE_AFFINITY = '0' }

Say "== plan =="
Say ("  output {0}, render scale {1}, upscaler {2}" -f $Output, $(if ($RenderScale) { $RenderScale } else { 'title 2/3' }), $settings.UPSCALER)
if ($tier -eq 'low' -or $tier -eq 'igpu') {
    Say "  too slow? Try -RenderScale 0.5 (640x360 internal under a 720p window) or -SkipPreset balanced"
}
if ($env:VICTORY_IGPU_FG -ge 2) {
    Say ("  frame generation: {0}x on {1} (mod menu Numpad 0 / F8 toggles live)" -f $env:VICTORY_IGPU_FG, $(if ($env:VICTORY_IGPU_FG_DEVICE -eq 'same') { 'primary GPU (same)' } else { 'secondary iGPU' }))
}
Say ("  texture pool on, L0 overflow cap {0} MB, residency{1}" -f $l0MaxMB, $(if ($limitedResidency) { ' (limited: RAM <= 32 GB)' } else { '' }))
Say ("  CPU threads: {0}" -f $(if ($useCpuProfile) { 'VICTORY_CPU_PROFILE=1 (runtime scales thin/land/map/wide/under/view/dstorage to your core count)' } else { "THIN_THREADS=$($settings.THIN_THREADS) LAND_THREADS=$($settings.LAND_THREADS) MAP_THREADS=$(if ($settings.ContainsKey('MAP_THREADS')) { $settings.MAP_THREADS } else { 'adaptive' })" } ))
Say ("  TITLE_HIGHEST=-1 (anti priority-inversion){0}{1}" -f $(if ($settings.ContainsKey('PLACE_APART')) { ', PLACE_APART=1 (hybrid)' } else { '' }), $(if ($UnlockTitleThreads) { ', TITLE_AFFINITY=0 (title threads UNPINNED - A/B it)' } else { '' }))
Say ("  audio off, sun shadows off, quality cuts on (switches: -Sound -SunShadow -KeepQuality)")
Say ("  memory watchdog: close game above {0} GB private, below {1} GB free RAM" -f $MaxGB, $MinFreeGB)

# ------------------------------------------------------------- prerequisites --

$game = Join-Path $GameDir 'game_scarlett_master.exe'
$problems = @()
if (-not (Test-Path $game)) { $problems += "no game_scarlett_master.exe in $GameDir (your own copy of the Xbox Series files)" }
if (-not (Test-Path $Exe)) { $problems += "no $Exe - build it first: cargo build --release" }
$exeDir = Split-Path -Parent $Exe
if (-not (Test-Path (Join-Path $exeDir 'D3D12\D3D12Core.dll')) -and -not (Test-Path (Join-Path $exeDir 'D3D12Core.dll'))) {
    $problems += 'no D3D12Core.dll (Agility SDK) in a D3D12 folder next to victory.exe'
}
if (-not $NoMenu -and -not (Test-Path "${env:ProgramFiles}\dotnet\shared\Microsoft.WindowsDesktop.App\8.0.*")) {
    $problems += '.NET 8 Desktop Runtime missing (needed for the mod menu; skip with -NoMenu)'
}
if ($ramGB -lt 32) { $problems += ("only {0} GB RAM: the game commits about 32 GB, expect OOM closes" -f $ramGB) }
if ($ramGB -lt 16) {
    $problems += ("{0} GB RAM is below the 16 GB floor: a fixed page file of 32-48 GB on an SSD is mandatory (System managed also works); adding RAM is the real fix" -f $ramGB)
}
$pfMinGB = if ($ramGB -lt 16) { 24 } else { 20 }
if (-not $pageFileAuto -and $pageFileGB -lt $pfMinGB) {
    $problems += ("page file is {0} GB: set it to System managed or a fixed {1} GB+ on an SSD" -f $pageFileGB, $pfMinGB)
}
if ($gpuIsIGpu) { $problems += 'no dedicated GPU detected: this port is experimental even on an RX 580, iGPUs are untested' }

if ($problems.Count -gt 0) {
    Say "== checks =="
    foreach ($p in $problems) { Warn $p }
} else {
    Say "== checks == all good"
}
if ($DryRun) { Say "(DryRun: not starting the game)"; return }
if (-not (Test-Path $game)) { throw "cannot run: $GameDir has no game files" }
if (-not (Test-Path $Exe)) { throw "cannot run: no $Exe" }

# ------------------------------------------------------------------ patches --

# In-memory byte patches (address=new:expected); the file on disk is not touched, and a patch is
# only applied where the expected bytes are found. Same list as rx580\run_rx580.ps1.
$patch = @('0x28d0d60=31c0c3:ffc9f7c1f7ffffff0f94c0c3')
if (-not $KeepQuality) {
    # quality settings (the idea and most addresses are from ToLIManl/VIctory-Hydra's engine.rs, GPL-3.0-or-later):
    # volumetrics 128, LOD scale 0.05, small object cull 3.5, vehicle LOD bias 1.5
    $patch += @(
        '0x1c9bea0=31c085c9b980000000c605c48b8b0601909090c4e279f7c9890582578b0683c007890d61578b0689055f578b06c3:31c085c9b980000000c605c48b8b06010f9fc0c4e279f7c9890582578b0683c007890d61578b0689055f578b06c3',
        '0x224360a=b8cdcc4c3d8905ebabf107c5f96ec090:c5fa1086d4000000c5fa1105e6abf107',
        '0x2243651=c705f161600400006040909090909090:c5fa10860c010000c5fa1105eb616004',
        '0x2243720=c70526d1d9060000c03f909090:c5fa108684010000e813bcca03',
        '0x1df504d=c5f81105af913608:c5f81105ab913608'
    )
    # trees, water, reflections, terrain detail
    $patch += @(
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
        '0x45f48b=9090909090909090:c5fa5f05457ab605'
    )
    if (-not $SunShadow) {
        $patch += @(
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
            '0x2243775=31c99090909090:837e68030f9dc1'
        )
    }
}
$env:VICTORY_PATCH = $patch -join ','

# --------------------------------------------------------------- skip file ---

# What the menu switches while the game runs (rx580/skip/skip_*.txt): passes left out, or run
# every 2nd or 4th frame (the runtime's parser: "%N" lines set the period for the hex hashes that
# follow, N=2..15; "%0" - off; "#..." - comments). Stock first-run set below; the menu keeps your
# own choices in %LOCALAPPDATA%\victory-rx580. -SkipPreset overwrites that file (the menu will
# take it back over on its next change); -ResetSkips restores the stock set.
$state = Join-Path $env:LOCALAPPDATA 'victory-rx580'
New-Item -ItemType Directory -Force $state | Out-Null
$skipFile = Join-Path $state 'skip.txt'
$skipDir = "$PSScriptRoot\..\rx580\skip"
$first = foreach ($k in 'sptrace', 'sprays', 'spfilter', 'spinject', 'killfx') { '%0'; Get-Content (Join-Path $skipDir "skip_$k.txt") }
$lines = $null
if ($SkipPreset) {
    # Presets are starting points, not tested sets: %0 leaves a pass out entirely (can ghost or
    # black out where a pass that shows something still runs - the menu's "Risky page" warning),
    # %2/%4 thin it out. Explore live with the menu first where you can.
    $extra = switch ($SkipPreset) {
        'conservative' { $null }  # the stock first-run set already is the conservative one
        'balanced' {
            # Ray-tracing infrastructure the card cannot show anyway (NOTES: "shows nothing on a
            # card without it"), thinned to every 2nd frame instead of cut.
            @{ rt = '%2'; probes = '%2'; probegather = '%2'; hzb = '%2'; hzbcpu = '%2' }
        }
        'aggressive' {
            # RT infrastructure fully off; the visible-effect groups every 4th frame.
            @{ rt = '%0'; probes = '%0'; probegather = '%0'; hzb = '%0'; hzbcpu = '%0';
               farshadow = '%4'; shadow = '%4'; ao = '%4'; dof = '%4'; fog = '%4'; fogvol = '%4';
               refl = '%4'; cullprev = '%4'; water = '%4'; cloudbake = '%4'; ptfxhit = '%4';
               bloodcut = '%4'; blooddecal = '%4' }
        }
    }
    $lines = @($first)
    if ($extra) {
        foreach ($k in $extra.Keys) {
            $f = Join-Path $skipDir "skip_$k.txt"
            if (-not (Test-Path $f)) { Warn "no skip list for '$k', skipped"; continue }
            $lines += $extra[$k]
            $lines += @(Get-Content $f)
        }
    }
} elseif ($ResetSkips -or -not (Test-Path (Join-Path $state 'modmenu.json'))) {
    $lines = @($first)
}
if ($Npcs -eq 'off') {
    # Hide pedestrian *rendering*: the shader hashes in mypc\skip\skip_npcs.txt, skipped
    # entirely (%0). Peds keep being simulated - traffic, audio and physics stay - and
    # their shadows/reflections can remain (the menu's "Risky page" caveat). The hashes
    # cannot ship with the repo: capture them from your own run (instructions in that file).
    $npcFile = Join-Path "$PSScriptRoot\skip" 'skip_npcs.txt'
    $npcHashes = @()
    if (Test-Path $npcFile) {
        $npcHashes = @(Get-Content $npcFile | Where-Object { $_ -match '^[0-9a-fA-F]{16}\s*$' } | ForEach-Object { $_.Trim() })
    }
    if ($npcHashes.Count -eq 0) {
        Warn '-Npcs off but mypc\skip\skip_npcs.txt holds no hashes yet (capture instructions in that file); NPCs stay ON'
    } else {
        if (-not $lines) { $lines = @($first) }
        $lines += '# npcs (run_mypc.ps1 -Npcs off)'
        $lines += '%0'
        $lines += $npcHashes
        Say "  NPCs off: $($npcHashes.Count) shader hashes added to the skip file"
    }
}
$preamble = @()
$appliedTexMax = if ($TexMax -gt 0) { $TexMax } elseif ($tier -eq 'low' -and -not $KeepQuality) { 1024 } else { 0 }
if ($appliedTexMax -gt 0) {
    $preamble += "@texmax=$appliedTexMax"
    Say ("  texture cap: @texmax={0} (fast world streaming & driving)" -f $appliedTexMax)
}
if ($Fg -ge 2) {
    $preamble += "@fg=$Fg"
    $preamble += "@fg_min_fps=0"
}
$bvhSkinBad = '^(023439f44041b689|1a77e876755eff12|207bf7d2f14a87e6|2cb480030989538a|3cf39f4495b908d0|409e2cddc90b6d0d|4518151afe8c6c09|60b09004fef7f2f1|64fe9fa3cb71d57f|6b39336022e5e663|71ab19b0a4669299|75bd00da58a1615c|77edaab306206e9a|81dc252c4d183e30|822e62ded676ef45|827b309e779552d7|82a2ad6d07417d36|878933b499cfa14d|8f9eb68d0c6dd5cf|904e7a51e3fab26c|90a0692af4320129|952fd529dd779b27|96d1ef386a0ddcfb|9db486cee396e315|9ffcaff533995118|a567b9ef845fb680|aff8936db59182b7|b5a672a450b321e2|b8e420aac4197681|c7213dc64c67638b|c7aef9c89f12051f|c968414adaaeb93d|ca2c77616107b128|cb90a66c7fe122aa|cd34b8dd52ee5c0c|ced45910ad577dcb|d28b4922384831fe|d3022ba8427bc72c|dd24ff46af3ae6ee|e06a21f3cea46973|f16876929fa64f9f)$'
if (Test-Path $skipFile) {
    $cleaned = @(Get-Content $skipFile | Where-Object { $_.Trim() -notmatch $bvhSkinBad -and $_ -notmatch '^@(small_cull|lod_scale|veh_cut)=' })
    Set-Content $skipFile $cleaned
}
if ($preamble.Count -gt 0) {
    if (-not $lines) {
        $existing = if (Test-Path $skipFile) { @(Get-Content $skipFile | Where-Object { $_ -notmatch '^@(texmax|fg|fg_min_fps|veh_cut|small_cull|lod_scale)=' -and $_.Trim() -notmatch $bvhSkinBad }) } else { @($first) }
        $lines = $preamble + $existing
    } else {
        $lines = $preamble + ($lines | Where-Object { $_.Trim() -notmatch $bvhSkinBad })
    }
}
if ($lines) {
    Set-Content $skipFile $lines
    if ($SkipPreset) { Say "  skip preset '$SkipPreset' written to $skipFile" }
    elseif ($ResetSkips) { Say '  skip file reset to the stock first-run set' }
}
$env:VICTORY_SKIP_FILE = $skipFile

$modMenuPath = Join-Path $state 'modmenu.json'
try {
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
    Say "  vehicle & world draw distance minimized to 0.1x in modmenu.json"
} catch {}

# Low traffic & pedestrian simulation density in title storage
$storageDirs = @(
    (Join-Path $env:LOCALAPPDATA 'victory\data\7952987A\storage'),
    (Join-Path $env:LOCALAPPDATA 'OldWolf\data-simo\7952987A\storage')
)
foreach ($dir in $storageDirs) {
    try {
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
        $cfg = Join-Path $dir 'settings.xml'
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
  </graphics>
</Settings>
'@ | Set-Content $cfg
            Say "  traffic & ped density minimized in $cfg"
        } else {
            [xml]$xml = Get-Content $cfg -Raw
            $changed = $false
            foreach ($tag in 'CityDensity', 'PedVarietyMultiplier', 'VehicleVarietyMultiplier') {
                $nodes = $xml.SelectNodes("//$tag")
                if ($nodes) {
                    foreach ($node in $nodes) {
                        if ($node.value -ne '0.000000') { $node.value = '0.000000'; $changed = $true }
                    }
                }
            }
            if ($changed) {
                $xml.Save($cfg)
                Say "  traffic & ped density minimized in $cfg"
            }
        }
    } catch {}
}

if ($FpsLog) {
    $fpsLog = Join-Path $state ('fps-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.jsonl')
    $env:VICTORY_FPS_LOG = $fpsLog
    Say "  fps log: $fpsLog (~4 lines/s while the HUD is visible; F3 hides the HUD and pauses it)"
    Say "  then:    .\mypc\summarize.ps1 $fpsLog    (A/B: run twice, then .\mypc\summarize.ps1 <runA> <runB>)"
}

# ------------------------------------------------------------------- launch --

if (-not $NoMenu) {
    $menu = "$PSScriptRoot\..\rx580\modmenu\bin\Release\net8.0-windows\modmenu.exe"
    if (Test-Path $menu) { Start-Process $menu } else { "no mod menu: dotnet build rx580\modmenu -c Release (.NET 8 SDK)" }
}

$watch = $null
if (-not $DryRun -and -not $NoWatchdog) {
    # memory watchdog: a run can take 20 GB and more
    $watch = Start-Job -ArgumentList $MaxGB, $MinFreeGB -ScriptBlock {
        param($maxGB, $minFreeGB)
        Start-Sleep 5
        while ($p = Get-Process victory -ErrorAction SilentlyContinue | Select-Object -First 1) {
            $free = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB
            $priv = $p.PrivateMemorySize64 / 1GB
            if ($maxGB -gt 0 -and $priv -gt $maxGB) {
                Stop-Process -Id $p.Id -Force
                return ("closed by the memory watchdog: game used {0:N1} GB private memory (limit: {1} GB)" -f $priv, $maxGB)
            }
            if ($minFreeGB -gt 0 -and $free -lt $minFreeGB) {
                Stop-Process -Id $p.Id -Force
                return ("closed by the memory watchdog: free RAM dropped to {0:N2} GB (floor: {1} GB). Close background apps or pass -MinFreeGB 0.1 / -NoWatchdog" -f $free, $minFreeGB)
            }
            Start-Sleep 2
        }
    }
}

$runArgs = @('run') + $(if (-not $DryRun) { '--execute' }) + @('--console', 'series-s', $game)
& $Exe @runArgs
$code = $LASTEXITCODE
if ($watch) {
    $watchResult = Receive-Job $watch -Wait -AutoRemoveJob
    if ($watchResult) { Say $watchResult }
}
Say "exit code $code"