# Summarize fps logs written by the runtime (VICTORY_FPS_LOG, set by
# mypc\run_mypc.ps1 -FpsLog) and A/B two runs against each other.
#
#   .\mypc\summarize.ps1 runA.jsonl
#   .\mypc\summarize.ps1 runA.jsonl runB.jsonl      (comparison: B vs A)
#   .\mypc\summarize.ps1 runA.jsonl -SkipSec 120    (drop the first 2 minutes: warm-up)
#
# One JSON object per line, ~4 per second while the HUD is visible (F3 toggles
# the HUD; the log pauses while it is hidden). Logs live in
# %LOCALAPPDATA%\victory-rx580\fps-*.jsonl.
param(
    [Parameter(Mandatory, Position = 0)][string]$FileA,
    [Parameter(Position = 1)][string]$FileB = '',
    [double]$SkipSec = 0
)

$ErrorActionPreference = 'Stop'

function Read-Run([string]$path, [double]$skipSec) {
    if (-not (Test-Path $path)) { throw "no such file: $path" }
    $rows = @(
        Get-Content $path |
            Where-Object { $_.Trim() } |
            ForEach-Object { try { $_ | ConvertFrom-Json } catch { $null } } |
            Where-Object { $_ }
    )
    if ($rows.Count -eq 0) { throw "no parsable JSON lines in $path" }
    $t0 = [double]$rows[0].t
    if ($skipSec -gt 0) {
        $rows = @($rows | Where-Object { ([double]$_.t - $t0) / 1000 -ge $skipSec })
        if ($rows.Count -eq 0) { throw "-SkipSec $skipSec dropped every sample in $path" }
    }
    $t1 = [double]$rows[$rows.Count - 1].t
    [pscustomobject]@{
        Path    = $path
        Samples = $rows.Count
        Seconds = [math]::Round(($t1 - $t0) / 1000, 1)
        Rows    = $rows
    }
}

function Sorted([object]$rows, [string]$prop) {
    [double[]]@($rows | ForEach-Object { [double]$_.$prop } | Sort-Object)
}

function Pct([double[]]$sorted, [double]$p) {
    if ($sorted.Count -eq 0) { return [double]0 }
    $i = [math]::Min($sorted.Count - 1, [math]::Max(0, [int][math]::Floor($p * ($sorted.Count - 1))))
    return $sorted[$i]
}

function Mean([double[]]$v) {
    if ($v.Count -eq 0) { return [double]0 }
    return [math]::Round(($v | Measure-Object -Average).Average, 2)
}

function Show-Run($run) {
    $frm = Sorted $run.Rows 'frame_ms'
    $fps = Sorted $run.Rows 'fps'
    $low1 = Sorted $run.Rows 'low1_fps'
    $draws = Sorted $run.Rows 'draws'
    $shared = Sorted $run.Rows 'vram_shared_gb'
    $ram = Sorted $run.Rows 'proc_ram_gb'
    $maxms = Sorted $run.Rows 'max_ms'
    Write-Host ("== {0}" -f $run.Path)
    Write-Host ("   {0} samples over {1} s" -f $run.Samples, $run.Seconds)
    Write-Host ("   frame_ms  median {0,8:N1}   p95 {1,8:N1}   worst {2,8:N1}" -f (Pct $frm 0.5), (Pct $frm 0.95), $maxms[$maxms.Count - 1])
    Write-Host ("   fps       median {0,8:N1}   mean {1,8:N1}   1% low mean {2,7:N1}" -f (Pct $fps 0.5), (Mean $fps), (Mean $low1))
    Write-Host ("   draws     median {0,8:N0}   shared VRAM median {1,5:N2} GB   proc RAM max {2,5:N1} GB" -f (Pct $draws 0.5), (Pct $shared 0.5), $ram[$ram.Count - 1])
}

$a = Read-Run $FileA $SkipSec
Show-Run $a

if ($FileB) {
    $b = Read-Run $FileB $SkipSec
    Show-Run $b

    Write-Host '== comparison (B vs A; "better" follows the direction that helps) =='
    $pairs = @(
        @('frame_ms median', (Pct (Sorted $a.Rows 'frame_ms') 0.5), (Pct (Sorted $b.Rows 'frame_ms') 0.5), 'lower'),
        @('frame_ms p95', (Pct (Sorted $a.Rows 'frame_ms') 0.95), (Pct (Sorted $b.Rows 'frame_ms') 0.95), 'lower'),
        @('fps median', (Pct (Sorted $a.Rows 'fps') 0.5), (Pct (Sorted $b.Rows 'fps') 0.5), 'higher'),
        @('1% low mean', (Mean (Sorted $a.Rows 'low1_fps')), (Mean (Sorted $b.Rows 'low1_fps')), 'higher'),
        @('draws median', (Pct (Sorted $a.Rows 'draws') 0.5), (Pct (Sorted $b.Rows 'draws') 0.5), 'info'),
        @('shared VRAM GB', (Pct (Sorted $a.Rows 'vram_shared_gb') 0.5), (Pct (Sorted $b.Rows 'vram_shared_gb') 0.5), 'info')
    )
    foreach ($row in $pairs) {
        $name = $row[0]
        $va = [double]$row[1]
        $vb = [double]$row[2]
        $mode = $row[3]
        if ($va -ne 0) {
            $pct = [math]::Round((($vb - $va) / $va) * 100, 1)
            $line = ("   {0,-16} {1,10:N1} -> {2,10:N1}  ({3:+0.0;-0.0}%)" -f $name, $va, $vb, $pct)
            if ($mode -eq 'lower') { $line += $(if ($pct -lt 0) { '  better' } elseif ($pct -gt 0) { '  worse' } else { '' }) }
            if ($mode -eq 'higher') { $line += $(if ($pct -gt 0) { '  better' } elseif ($pct -lt 0) { '  worse' } else { '' }) }
            Write-Host $line
        } else {
            Write-Host (("   {0,-16} {1,10:N1} -> {2,10:N1}" -f $name, $va, $vb))
        }
    }
    Write-Host '== note: same route, same duration, one change between the two runs =='
}