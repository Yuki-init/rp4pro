# Erases the spare microSD (Disk 3) and lays out: p1 FAT32 "RP4BOOT" 512 MB (Android-visible),
# p2 = rest of card, Linux filesystem type, left unformatted (ext4 is made at milestone 1).
# Refuses to run unless the disk still matches the exact size and GUID confirmed with the user.
$ErrorActionPreference = 'Stop'
$log = Join-Path $PSScriptRoot 'prepare-spare-card.log'
Start-Transcript -Path $log -Force | Out-Null
try {
    $n = 3
    $expectSize = 63864569856
    $expectGuid = '{cf78e43c-870c-49ae-9f8e-cb3e5c7bf0db}'
    $d = Get-Disk -Number $n
    "Disk $n : $($d.FriendlyName) bus=$($d.BusType) size=$($d.Size) guid=$($d.Guid) boot=$($d.IsBoot) system=$($d.IsSystem)"
    if ($d.Size -ne $expectSize -or $d.Guid -ne $expectGuid -or $d.BusType -ne 'USB' -or $d.IsBoot -or $d.IsSystem) {
        throw "Disk $n does not match the confirmed spare card. Nothing was changed."
    }
    if ((Get-Partition -DiskNumber $n -ErrorAction SilentlyContinue).Count -gt 0) {
        Clear-Disk -Number $n -RemoveData -RemoveOEM -Confirm:$false
    }
    $d = Get-Disk -Number $n
    if ($d.PartitionStyle -eq 'RAW') { Initialize-Disk -Number $n -PartitionStyle GPT }
    elseif ($d.PartitionStyle -ne 'GPT') { Set-Disk -Number $n -PartitionStyle GPT }
    # p1: Microsoft basic data (Android's vold only mounts this type on GPT disks)
    $p1 = New-Partition -DiskNumber $n -Size 512MB -GptType '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}' -AssignDriveLetter
    Format-Volume -Partition $p1 -FileSystem FAT32 -NewFileSystemLabel 'RP4BOOT' -Confirm:$false | Out-Null
    # p2: Linux filesystem data, unformatted for now
    New-Partition -DiskNumber $n -UseMaximumSize -GptType '{0fc63daf-8483-4772-8e79-3d69d8477de4}' | Out-Null
    "DONE"
    Get-Partition -DiskNumber $n | Select-Object PartitionNumber, DriveLetter, Size, GptType | Format-Table -AutoSize | Out-String
    Get-Volume -Partition $p1 | Select-Object DriveLetter, FileSystemLabel, FileSystem, Size | Format-Table -AutoSize | Out-String
} catch {
    "ERROR: $_"
} finally {
    Stop-Transcript | Out-Null
}
