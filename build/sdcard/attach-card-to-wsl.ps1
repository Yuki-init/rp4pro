# Attaches (or detaches with -Detach) the spare microSD to WSL as a bare disk, so Linux tools can
# format partition 2 as ext4. Finds the card by its GPT GUID and size, never by disk number.
param([switch]$Detach)
$ErrorActionPreference = 'Stop'
$log = Join-Path $PSScriptRoot 'attach-card-to-wsl.log'
Start-Transcript -Path $log -Force | Out-Null
try {
    $expectSize = 63864569856
    $expectGuid = '{cf78e43c-870c-49ae-9f8e-cb3e5c7bf0db}'
    $d = Get-Disk | Where-Object { $_.Guid -eq $expectGuid }
    if (-not $d) { throw "Spare card (GUID $expectGuid) not found. Is it in the PC's card reader?" }
    "Disk $($d.Number): $($d.FriendlyName) bus=$($d.BusType) size=$($d.Size) partitions=$($d.NumberOfPartitions)"
    if ($d.Size -ne $expectSize -or $d.BusType -ne 'USB' -or $d.IsBoot -or $d.IsSystem -or $d.NumberOfPartitions -ne 2) {
        throw "Disk does not match the spare card layout. Nothing was changed."
    }
    $path = "\\.\PHYSICALDRIVE$($d.Number)"
    if ($Detach) { wsl.exe --unmount $path; "detached $path" }
    else { wsl.exe --mount $path --bare; "attached $path" }
    "wsl exit code: $LASTEXITCODE"
} catch {
    "ERROR: $_"
} finally {
    Stop-Transcript | Out-Null
}
