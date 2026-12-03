# Snapshots the game's save folder while you play - this port can hang the GPU or
# freeze the PC (rx580/NOTES.md), and the whole guide says "save your work".
#
#   .\mypc\save_guard.ps1                                   (defaults, every 5 minutes)
#   .\mypc\save_guard.ps1 -Minutes 2 -To E:\saves-backup
#
# Leave it running in another PowerShell while you play; Ctrl+C stops it.
# The newest $Keep snapshots are kept, older ones are pruned.
param(
    # Where the title saves (persistent local storage). Default per victory.example.toml;
    # if you set VICTORY_DATA_DIR to somewhere else, pass that folder with -From.
    [string]$From = (Join-Path $env:LOCALAPPDATA 'victory\data'),
    [string]$To = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'victory-save-backups'),
    [int]$Minutes = 5,
    [int]$Keep = 20
)

$ErrorActionPreference = 'Stop'
Write-Host "watching $From -> $To every $Minutes min (keeping $Keep snapshots, Ctrl+C to stop)"
if (-not (Test-Path $From)) {
    Write-Host "  [!] $From does not exist yet - start the game once, or pass -From your VICTORY_DATA_DIR"
}

while ($true) {
    if (Test-Path $From) {
        $snap = Join-Path $To ('snap-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        try {
            New-Item -ItemType Directory -Force $snap | Out-Null
            Copy-Item (Join-Path $From '*') $snap -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host ("[{0}] snapshot -> {1}" -f (Get-Date -Format 'HH:mm:ss'), $snap)
            Get-ChildItem $To -Directory -Filter 'snap-*' |
                Sort-Object Name -Descending |
                Select-Object -Skip $Keep |
                Remove-Item -Recurse -Force
        } catch {
            Write-Host "[!] snapshot failed: $_"
        }
    }
    Start-Sleep ($Minutes * 60)
}