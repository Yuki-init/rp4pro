# Raw-writes build\out\rootfs-m1.ext4 into partition 2 of the spare microSD, then reads it back
# and compares SHA-256. Only bytes inside partition 2 are written. Refuses on any mismatch.
param([switch]$VerifyOnly)
$ErrorActionPreference = 'Stop'
$log = Join-Path $PSScriptRoot 'write-rootfs-to-card.log'
Start-Transcript -Path $log -Force | Out-Null
$disk = $null
try {
    $img = Join-Path $PSScriptRoot '..\out\rootfs-m1.ext4' | Resolve-Path
    $expectHash = (Get-Content "$img.sha256").Split(' ')[0].ToUpper()
    $expectSize = 63864569856
    $expectGuid = '{cf78e43c-870c-49ae-9f8e-cb3e5c7bf0db}'
    $linuxType = '{0fc63daf-8483-4772-8e79-3d69d8477de4}'
    $d = Get-Disk | Where-Object { $_.Guid -eq $expectGuid }
    if (-not $d) { throw "Spare card (GUID $expectGuid) not found." }
    if ($d.IsOffline) {   # left offline by the earlier wsl --mount attempt
        Set-Disk -Number $d.Number -IsOffline $false; Start-Sleep 3
        $d = Get-Disk -Number $d.Number; "brought disk $($d.Number) online"
    }
    $p1 = Get-Partition -DiskNumber $d.Number -PartitionNumber 1
    $p2 = Get-Partition -DiskNumber $d.Number -PartitionNumber 2
    $v1 = Get-Volume -Partition $p1
    $len = (Get-Item $img).Length
    "Disk $($d.Number) size=$($d.Size) parts=$($d.NumberOfPartitions) p1=$($v1.FileSystem)/$($v1.FileSystemLabel) p2 offset=$($p2.Offset) size=$($p2.Size) type=$($p2.GptType)"
    "image $img : $len bytes, sha256 $expectHash"
    if ($d.Size -ne $expectSize -or $d.BusType -ne 'USB' -or $d.IsBoot -or $d.IsSystem -or $d.NumberOfPartitions -ne 2 `
        -or $v1.FileSystemLabel -ne 'RP4BOOT' -or $p2.GptType -ne $linuxType -or $len -gt $p2.Size -or ($len % 4096) -ne 0) {
        throw "Card or image does not match the expected layout. Nothing was written."
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    $fh = (Get-FileHash $img -Algorithm SHA256).Hash
    if ($fh -ne $expectHash) { throw "Image file hash $fh does not match its .sha256. Nothing was written." }

    $chunk = 4MB
    $buf = New-Object byte[] $chunk
    $src = [IO.File]::OpenRead($img)
    $disk = New-Object IO.FileStream("\\.\PHYSICALDRIVE$($d.Number)", [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite, 4096, [IO.FileOptions]::WriteThrough)
    $disk.Seek($p2.Offset, [IO.SeekOrigin]::Begin) | Out-Null
    $done = 0; $t = [Diagnostics.Stopwatch]::StartNew()
    if ($VerifyOnly) { "verify only: skipping write" } else {
    while (($n = $src.Read($buf, 0, $chunk)) -gt 0) {
        $disk.Write($buf, 0, $n); $done += $n
        if (($done % 512MB) -eq 0) { "written {0:N0} MB ({1:N1} MB/s)" -f ($done/1MB), ($done/1MB/$t.Elapsed.TotalSeconds) }
    }
    $disk.Flush()
    "write done: $done bytes in $([int]$t.Elapsed.TotalSeconds) s"
    }
    $src.Close()

    $disk.Seek($p2.Offset, [IO.SeekOrigin]::Begin) | Out-Null
    $left = $len
    while ($left -gt 0) {
        $want = [int][Math]::Min([long]$chunk, [long]$left)
        $n = $disk.Read($buf, 0, $want)
        if ($n -le 0) { throw "short read-back" }
        if ($left -eq $n) { $sha.TransformFinalBlock($buf, 0, $n) | Out-Null } else { $sha.TransformBlock($buf, 0, $n, $null, 0) | Out-Null }
        $left -= $n
    }
    $back = ($sha.Hash | ForEach-Object { $_.ToString('X2') }) -join ''
    "read-back sha256 $back"
    if ($back -eq $expectHash) { "VERIFY OK" } else { "VERIFY FAILED" }
} catch {
    "ERROR: $_"
} finally {
    if ($disk) { $disk.Close() }
    Stop-Transcript | Out-Null
}
