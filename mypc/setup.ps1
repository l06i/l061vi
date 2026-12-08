# One-time PC preparation for the Old Wolf / VIctory GTA VI runtime.
#
#   .\mypc\setup.ps1 -GameDir D:\path\to\game          (checks only, changes nothing)
#   .\mypc\setup.ps1 -GameDir D:\path\to\game -Apply   (as administrator)
#   .\mypc\setup.ps1 -UnblockNetwork                   (remove the firewall rule again)
#
# -Apply does two things:
#   1. Page file: system managed (recommended), or a fixed size with -PageFileGB <n> on C:.
#      The game commits about 32 GB, so RAM + page file should be at least 40 GB.
#      A reboot applies the change.
#   2. Firewall: an outbound BLOCK rule for game_scarlett_master.exe. The game's crash
#      reporter has been reported by the community to upload a memory dump from your IP
#      on every crash; the rule keeps that - and any other outbound - off your network.
#
# Neither change touches the game files or the repo.
param(
    [string]$GameDir = '',
    [switch]$Apply,
    [int]$PageFileGB = 0,        # 0 = system managed (recommended); >0 = fixed size on C:
    [switch]$NoFirewall,
    [switch]$NoPageFile,
    [switch]$UnblockNetwork
)

$ErrorActionPreference = 'Stop'
function Say($t) { Write-Host $t }
function Warn($t) { Write-Host "  [!] $t" -ForegroundColor Yellow }
function Ok($t) { Write-Host "  [ok] $t" -ForegroundColor Green }

function Test-Admin {
    $id = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $id.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

$ruleName = 'Old Wolf: block GTA VI outbound (crash reporter)'

if ($UnblockNetwork) {
    if (-not (Test-Admin)) { throw 'run as administrator to remove the firewall rule' }
    Remove-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
    Say 'firewall rule removed (if it existed)'
    return
}

Say '== checks =='

if ($GameDir) {
    $game = Join-Path $GameDir 'game_scarlett_master.exe'
    if (Test-Path $game) { Ok "game files: $game" } else { Warn "no game_scarlett_master.exe in $GameDir" }
} else {
    Warn 'no -GameDir given (game and firewall checks skipped)'
}

$exe = Join-Path "$PSScriptRoot\..\target\release\victory.exe"
if (Test-Path $exe) {
    Ok 'victory.exe is built'
    $exeDir = Split-Path -Parent $exe
    if ((Test-Path (Join-Path $exeDir 'D3D12\D3D12Core.dll')) -or (Test-Path (Join-Path $exeDir 'D3D12Core.dll'))) {
        Ok 'D3D12Core.dll (Agility SDK) next to it'
    } else {
        Warn 'no D3D12Core.dll next to victory.exe - put the Agility SDK D3D12 folder there'
    }
} else {
    Warn 'victory.exe not built yet: cargo build --release'
}

if (Test-Path "${env:ProgramFiles}\dotnet\shared\Microsoft.WindowsDesktop.App\8.0.*") {
    Ok '.NET 8 Desktop Runtime present (mod menu)'
} else {
    Warn '.NET 8 Desktop Runtime missing - needed for the mod menu (run_mypc.ps1 -NoMenu skips it)'
}

$ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 0)
$pageFileAuto = [bool](Get-CimInstance Win32_ComputerSystem).AutomaticManagedPagefile
$pf = Get-CimInstance Win32_PageFileUsage -ErrorAction SilentlyContinue
$pfGB = if ($pf) { [math]::Round((($pf | Measure-Object AllocatedBaseSize -Sum).Sum) / 1024, 1) } else { 0 }
Say ("  RAM {0} GB, page file {1}" -f $ramGB, $(if ($pageFileAuto) { 'system managed' } else { "$pfGB GB fixed" }))
if ($ramGB -lt 32) { Warn 'under 32 GB RAM: the game commits about 32 GB total, the page file must cover the rest' }
if (-not $pageFileAuto -and $pfGB -lt 24) { Warn "the fixed page file is only $pfGB GB: -Apply sets system managed (or -PageFileGB for a fixed size)" }

$drive = $env:SystemDrive.TrimEnd(':')
$freeGB = [math]::Round((Get-PSDrive $drive).Free / 1GB, 1)
if ($freeGB -ge 10) { Ok "${drive}: has $freeGB GB free" } else { Warn "${drive}: only $freeGB GB free (about 2 GB needed for shader cache + saves)" }

if (-not $Apply) {
    Say ''
    Say 'nothing changed. Re-run with -Apply (as administrator) to fix the page file and add the firewall rule.'
    return
}
if (-not (Test-Admin)) { throw '-Apply needs an administrator PowerShell' }

if (-not $NoPageFile) {
    if ($PageFileGB -gt 0) {
        Set-CimInstance -Query 'SELECT * FROM Win32_ComputerSystem' -PropertyObject @{ AutomaticManagedPagefile = $false }
        Get-CimInstance Win32_PageFileSetting | Remove-CimInstance
        New-CimInstance -ClassName Win32_PageFileSetting -Property @{ Name = "C:\pagefile.sys"; InitialSize = $PageFileGB * 1024; MaximumSize = $PageFileGB * 1024 } | Out-Null
        Say "page file set to a fixed $PageFileGB GB on C: (reboot to apply)"
    } else {
        Set-CimInstance -Query 'SELECT * FROM Win32_ComputerSystem' -PropertyObject @{ AutomaticManagedPagefile = $true }
        Get-CimInstance Win32_PageFileSetting | Remove-CimInstance
        Say 'page file set to system managed (reboot to apply)'
    }
}

if (-not $NoFirewall) {
    if (-not $GameDir) {
        Warn 'no -GameDir: skipping the firewall rule'
    } else {
        $gameExe = Join-Path $GameDir 'game_scarlett_master.exe'
        if (-not (Test-Path $gameExe)) {
            Warn "no $gameExe - skipping the firewall rule"
        } else {
            Remove-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
            New-NetFirewallRule -DisplayName $ruleName -Direction Outbound -Program $gameExe -Action Block -Profile Any -Enabled True | Out-Null
            Ok "outbound blocked for game_scarlett_master.exe (the crash reporter can no longer upload; -UnblockNetwork reverts)"
        }
    }
}

Say 'done. Reboot if the page file changed, then run mypc\run_mypc.ps1.'