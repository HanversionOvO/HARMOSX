<#
.SYNOPSIS
  HARMOSX by MikannQAQ - Zero-USB Single-OS macOS 15.6.1 In-Place Installer (Windows Stage)
.DESCRIPTION
  Runs inside any Oseasy ARM64 Windows VM (no USB drive, no hdc, no host tweaks):
    1. Validates payload.bin (OSEASYMACOSISO01 magic + header CRC32) and BOOTAA64.EFI.
    2. Safely shrinks C: (or reuses an existing tail staging partition) to stage payload.bin
       at the tail of Disk 0, strictly beyond the front 22.5 GiB macOS target area.
    3. Stages \EFI\HARMOSX\BOOTAA64.EFI + \EFI\OseasyBoot\iso-anchor.bin on the existing ESP.
    4. Configures a one-shot UEFI BootNext entry via bcdedit and reboots into the HARMOSX
       UEFI installer, which atomically installs pure Single-OS macOS (P1=ESP, P2=APFS 100%).
#>
[CmdletBinding()]
param(
    [string]$KitDir = $PSScriptRoot,
    [switch]$SelfTestOnly
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public static class HarmosxNativeStager {
    private const uint GENERIC_READ = 0x80000000;
    private const uint GENERIC_WRITE = 0x40000000;
    private const uint FILE_SHARE_READ = 0x00000001;
    private const uint FILE_SHARE_WRITE = 0x00000002;
    private const uint OPEN_EXISTING = 3;
    private const uint FILE_FLAG_WRITE_THROUGH = 0x80000000;

    private const uint IOCTL_DISK_GET_PARTITION_INFO_EX = 0x00070048;
    private const uint FSCTL_LOCK_VOLUME = 0x00090018;
    private const uint FSCTL_DISMOUNT_VOLUME = 0x00090020;
    private const uint FSCTL_ALLOW_EXTENDED_DASD_IO = 0x00090083;

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern SafeFileHandle CreateFileW(
        string lpFileName, uint dwDesiredAccess, uint dwShareMode,
        IntPtr lpSecurityAttributes, uint dwCreationDisposition,
        uint dwFlagsAndAttributes, IntPtr hTemplateFile);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool DeviceIoControl(
        SafeFileHandle hDevice, uint dwIoControlCode,
        IntPtr lpInBuffer, uint nInBufferSize,
        byte[] lpOutBuffer, uint nOutBufferSize,
        out uint lpBytesReturned, IntPtr lpOverlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool WriteFile(
        SafeFileHandle hFile, byte[] lpBuffer, uint nNumberOfBytesToWrite,
        out uint lpNumberOfBytesWritten, IntPtr lpOverlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool ReadFile(
        SafeFileHandle hFile, byte[] lpBuffer, uint nNumberOfBytesToRead,
        out uint lpNumberOfBytesRead, IntPtr lpOverlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetFilePointerEx(
        SafeFileHandle hFile, long liDistanceToMove, out long lpNewFilePointer, uint dwMoveMethod);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool FlushFileBuffers(SafeFileHandle hFile);

    public static uint Crc32(byte[] data, int offset, int length) {
        uint c = 0xFFFFFFFFu;
        for (int i = 0; i < length; i++) {
            c ^= data[offset + i];
            for (int j = 0; j < 8; j++) {
                c = (c >> 1) ^ (0xEDB88320u & (0u - (c & 1u)));
            }
        }
        return ~c;
    }

    public static uint HeaderCrc32(byte[] hdr136) {
        if (hdr136 == null || hdr136.Length < 136) throw new ArgumentException("Header must be >= 136 bytes");
        byte[] copy = new byte[136];
        Buffer.BlockCopy(hdr136, 0, copy, 0, 136);
        copy[20] = 0; copy[21] = 0; copy[22] = 0; copy[23] = 0;
        return Crc32(copy, 0, 136);
    }

    public static long[] GetPartitionExtent(string devicePath) {
        using (SafeFileHandle h = CreateFileW(devicePath, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                              IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero)) {
            if (h.IsInvalid) throw new IOException("CreateFile failed on " + devicePath + " err=" + Marshal.GetLastWin32Error());
            byte[] buf = new byte[256];
            uint ret = 0;
            if (!DeviceIoControl(h, IOCTL_DISK_GET_PARTITION_INFO_EX, IntPtr.Zero, 0, buf, (uint)buf.Length, out ret, IntPtr.Zero)) {
                throw new IOException("IOCTL_DISK_GET_PARTITION_INFO_EX failed err=" + Marshal.GetLastWin32Error());
            }
            // PARTITION_INFORMATION_EX: offset 0 = PartitionStyle (4B), pad (4B), offset 8 = StartingOffset (8B), offset 16 = PartitionLength (8B)
            long startOff = BitConverter.ToInt64(buf, 8);
            long partLen = BitConverter.ToInt64(buf, 16);
            return new long[] { startOff, partLen };
        }
    }

    public static byte[] ReadFirstSector(string devicePath) {
        using (SafeFileHandle h = CreateFileW(devicePath, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                              IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero)) {
            if (h.IsInvalid) return null;
            byte[] buf = new byte[512];
            uint read = 0;
            if (!ReadFile(h, buf, 512, out read, IntPtr.Zero) || read != 512) return null;
            return buf;
        }
    }

    public static void StreamPayloadPartsToPartition(string[] payloadParts, string devicePath, long expectedStartOffset, long minSafeOffset, uint expectedHdrCrc) {
        if (payloadParts == null || payloadParts.Length == 0) {
            throw new ArgumentException("No payload files specified.");
        }
        long totalBytes = 0;
        for (int i = 0; i < payloadParts.Length; i++) {
            totalBytes += new FileInfo(payloadParts[i]).Length;
        }
        if (totalBytes <= 0 || (totalBytes % 2048) != 0) {
            throw new InvalidDataException("Total payload size must be a positive multiple of 2048 bytes.");
        }

        using (SafeFileHandle h = CreateFileW(devicePath, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                              IntPtr.Zero, OPEN_EXISTING, FILE_FLAG_WRITE_THROUGH, IntPtr.Zero)) {
            if (h.IsInvalid) throw new IOException("Cannot open raw staging partition " + devicePath + " err=" + Marshal.GetLastWin32Error());

            byte[] pinfo = new byte[256];
            uint ret = 0;
            if (!DeviceIoControl(h, IOCTL_DISK_GET_PARTITION_INFO_EX, IntPtr.Zero, 0, pinfo, (uint)pinfo.Length, out ret, IntPtr.Zero)) {
                throw new IOException("IOCTL_DISK_GET_PARTITION_INFO_EX failed err=" + Marshal.GetLastWin32Error());
            }
            long startOff = BitConverter.ToInt64(pinfo, 8);
            long partLen = BitConverter.ToInt64(pinfo, 16);
            if (startOff != expectedStartOffset) {
                throw new IOException("Partition StartingOffset mismatch: kernel=" + startOff + " expected=" + expectedStartOffset);
            }
            if (startOff < minSafeOffset) {
                throw new IOException("Safety stop: staging partition offset " + startOff + " overlaps target macOS area < " + minSafeOffset);
            }
            if (partLen < totalBytes) {
                throw new IOException("Staging partition too small: " + partLen + " < " + totalBytes);
            }

            // Best-effort lock & dismount (raw unformatted partition may return benign error on dismount)
            DeviceIoControl(h, FSCTL_ALLOW_EXTENDED_DASD_IO, IntPtr.Zero, 0, null, 0, out ret, IntPtr.Zero);
            DeviceIoControl(h, FSCTL_LOCK_VOLUME, IntPtr.Zero, 0, null, 0, out ret, IntPtr.Zero);
            DeviceIoControl(h, FSCTL_DISMOUNT_VOLUME, IntPtr.Zero, 0, null, 0, out ret, IntPtr.Zero);

            const int BUF_SIZE = 4 * 1024 * 1024; // 4 MiB sector-aligned chunks
            byte[] buf = new byte[BUF_SIZE];
            long writtenTotal = 0;
            long lastPct = -1;
            DateTime t0 = DateTime.UtcNow;

            int partIdx = 0;
            FileStream curStream = new FileStream(payloadParts[0], FileMode.Open, FileAccess.Read, FileShare.Read, BUF_SIZE);
            try {
                while (writtenTotal < totalBytes) {
                    int want = (int)Math.Min((long)BUF_SIZE, totalBytes - writtenTotal);
                    int got = 0;
                    while (got < want) {
                        int n = curStream.Read(buf, got, want - got);
                        if (n > 0) {
                            got += n;
                        } else {
                            curStream.Dispose();
                            curStream = null;
                            partIdx++;
                            if (partIdx >= payloadParts.Length) {
                                throw new EndOfStreamException("Unexpected EOF across payload parts at " + (writtenTotal + got));
                            }
                            curStream = new FileStream(payloadParts[partIdx], FileMode.Open, FileAccess.Read, FileShare.Read, BUF_SIZE);
                        }
                    }
                    uint wrote = 0;
                    if (!WriteFile(h, buf, (uint)got, out wrote, IntPtr.Zero) || wrote != (uint)got) {
                        throw new IOException("WriteFile failed at offset " + writtenTotal + " err=" + Marshal.GetLastWin32Error());
                    }
                    writtenTotal += got;
                    long pct = (writtenTotal * 100L) / totalBytes;
                    if (pct != lastPct) {
                        double sec = Math.Max(0.1, (DateTime.UtcNow - t0).TotalSeconds);
                        double mbps = (writtenTotal / (1024.0 * 1024.0)) / sec;
                        Console.Write("\r  写入安装载荷: {0,3}% ({1} / {2} MiB, {3:F1} MiB/s)   ",
                            pct, writtenTotal / (1024 * 1024), totalBytes / (1024 * 1024), mbps);
                        lastPct = pct;
                    }
                }
            } finally {
                if (curStream != null) curStream.Dispose();
            }
            Console.WriteLine();
            FlushFileBuffers(h);

            // Readback verify first sector on raw staging partition
            long newPos = 0;
            if (!SetFilePointerEx(h, 0, out newPos, 0)) {
                throw new IOException("Seek to 0 failed for readback verify err=" + Marshal.GetLastWin32Error());
            }
            byte[] verify = new byte[512];
            uint vread = 0;
            if (!ReadFile(h, verify, 512, out vread, IntPtr.Zero) || vread != 512) {
                throw new IOException("Readback failed err=" + Marshal.GetLastWin32Error());
            }
            string magic = System.Text.Encoding.ASCII.GetString(verify, 0, 16);
            uint rcrc = HeaderCrc32(verify);
            uint storedCrc = BitConverter.ToUInt32(verify, 20);
            if (magic != "OSEASYMACOSISO01" || rcrc != expectedHdrCrc || storedCrc != expectedHdrCrc) {
                throw new IOException("Staging partition readback header mismatch!");
            }
        }
    }

    public static void StreamPayloadToPartition(string payloadPath, string devicePath, long expectedStartOffset, long minSafeOffset, uint expectedHdrCrc) {
        StreamPayloadPartsToPartition(new string[] { payloadPath }, devicePath, expectedStartOffset, minSafeOffset, expectedHdrCrc);
    }

    public static void WriteAnchorFile(string path, ulong headerByteOffset, uint headerCrc32, uint flags) {
        byte[] anchor = new byte[32];
        byte[] magic = System.Text.Encoding.ASCII.GetBytes("OSEASYANCHOR0001");
        Buffer.BlockCopy(magic, 0, anchor, 0, 16);
        Buffer.BlockCopy(BitConverter.GetBytes(headerByteOffset), 0, anchor, 16, 8);
        Buffer.BlockCopy(BitConverter.GetBytes(headerCrc32), 0, anchor, 24, 4);
        Buffer.BlockCopy(BitConverter.GetBytes(flags), 0, anchor, 28, 4);
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllBytes(path, anchor);
        byte[] check = File.ReadAllBytes(path);
        if (check.Length != 32) throw new IOException("Anchor file size mismatch");
        for (int i = 0; i < 32; i++) {
            if (check[i] != anchor[i]) throw new IOException("Anchor file readback mismatch");
        }
    }
}
'@

if ($SelfTestOnly) {
    $zero136 = New-Object byte[] 136
    $c = [HarmosxNativeStager]::HeaderCrc32($zero136)
    Write-Host "SELFTEST_OK crc=0x$($c.ToString('X8'))"
    exit 0
}

try {

Write-Host ""
Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "   HARMOSX by MikannQAQ - 单系统 macOS 15.6.1 零 U 盘一键安装器" -ForegroundColor White
Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host ""

# 0. Verify Administrator
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "请右键以「管理员身份运行」本安装程序。"
}

# 1. Validate payload.bin (or split payload.bin.001..N from Releases) & BOOTAA64.EFI
if (-not (Test-Path -LiteralPath $KitDir)) {
    throw "管理员进程无法访问路径: $KitDir`n如果该文件夹位于网络共享盘，请先将其复制到 Windows 桌面后再双击运行。"
}
$payloadSingle = Join-Path $KitDir 'payload.bin'
$efiPath       = Join-Path $KitDir 'BOOTAA64.EFI'
if (-not (Test-Path -LiteralPath $efiPath)) { throw "未找到 UEFI 安装程序: $efiPath" }

$payloadParts = @()
if (Test-Path -LiteralPath $payloadSingle) {
    $payloadParts = @($payloadSingle)
} else {
    $partFiles = @(
        Get-ChildItem -LiteralPath $KitDir -File -Filter 'payload.bin.*' |
        Where-Object { $_.Name -match '^payload\.bin\.(\d{3})$' } |
        Sort-Object { [int]($_.Name -replace '^payload\.bin\.', '') }
    )
    if ($partFiles.Count -eq 0) {
        throw "未找到安装载荷文件！`n请从 Release 页面下载全部 payload.bin.001 ~ payload.bin.007（或完整 payload.bin）放到当前目录:`n  $KitDir"
    }
    for ($i = 0; $i -lt $partFiles.Count; $i++) {
        $expectedName = ('payload.bin.{0:D3}' -f ($i + 1))
        if ($partFiles[$i].Name -ne $expectedName) {
            throw "缺少分片文件 $expectedName！请确认所有 payload.bin.001 ~ payload.bin.007 均已完整下载到同一目录。"
        }
        $payloadParts += $partFiles[$i].FullName
    }
}

Write-Host "[1/5] 校验安装载荷文件头..." -ForegroundColor Yellow
[uint64]$payloadBytes = 0
foreach ($pf in $payloadParts) {
    $payloadBytes += [uint64](Get-Item -LiteralPath $pf).Length
}
$hdrBytes = New-Object byte[] 136
$fs = [System.IO.File]::OpenRead($payloadParts[0])
try {
    if ($fs.Read($hdrBytes, 0, 136) -ne 136) { throw "载荷头部读取不完整" }
} finally {
    $fs.Close()
}
$magic = [System.Text.Encoding]::ASCII.GetString($hdrBytes, 0, 16)
$ver = [BitConverter]::ToUInt32($hdrBytes, 16)
$storedHdrCrc = [BitConverter]::ToUInt32($hdrBytes, 20)
$calcHdrCrc = [HarmosxNativeStager]::HeaderCrc32($hdrBytes)
$espBytes = [BitConverter]::ToUInt64($hdrBytes, 40)
$apfsBytes = [BitConverter]::ToUInt64($hdrBytes, 48)
$declaredTotal = [BitConverter]::ToUInt64($hdrBytes, 56)

if ($magic -ne 'OSEASYMACOSISO01' -or $ver -ne 1 -or $storedHdrCrc -ne $calcHdrCrc) {
    throw "payload 头部魔数或 CRC32 校验失败（payload.bin 或 payload.bin.001 可能损坏或下载不完整）！"
}
if ($declaredTotal -ne $payloadBytes) {
    throw ("payload 总大小不匹配: 当前={0} 字节，预期={1} 字节（可能漏下载了部分分片或有分片未下完）！" -f $payloadBytes, $declaredTotal)
}
$modeDesc = if ($payloadParts.Count -gt 1) { "$($payloadParts.Count) 个分片自动流式读取" } else { "单文件" }
Write-Host ("  安装载荷校验通过 [{0}] ({1:F2} GiB, APFS={2:F2} GiB, CRC32=0x{3:X8})" -f $modeDesc, ($payloadBytes / 1GB), ($apfsBytes / 1GB), $storedHdrCrc) -ForegroundColor Green

# 2. Inspect Disk 0
Write-Host "[2/5] 检查虚拟磁盘 (Disk 0) 布局..." -ForegroundColor Yellow
$disk0 = Get-Disk -Number 0
if ($disk0.PartitionStyle -ne 'GPT') {
    throw "Disk 0 不是 GPT 分区表（当前: $($disk0.PartitionStyle)），不支持自动安装。"
}
$diskSize = [uint64]$disk0.Size
$minDisk = [uint64]64 * 1024 * 1024 * 1024
$maxDisk = [uint64]2 * 1024 * 1024 * 1024 * 1024
if ($diskSize -lt $minDisk -or $diskSize -gt $maxDisk) {
    throw ("虚拟磁盘容量必须在 64 GiB ~ 2 TiB 之间（当前: {0:F1} GiB）。" -f ($diskSize / 1GB))
}

$targetEndBytes = [uint64](1050624 * 512) + $apfsBytes
$minSafeOffset = $targetEndBytes + ([uint64]64 * 1024 * 1024)
$requiredStageBytes = [uint64]([Math]::Ceiling($payloadBytes / 1MB) * 1MB) + ([uint64]64 * 1024 * 1024)
$backupGptStart = $diskSize - [uint64](33 * 512)

Write-Host ("  Disk 0 容量: {0:F1} GiB (GPT) | 目标写入区: 0 ~ {1:F2} GiB | 安全尾部起止 >= {2:F2} GiB" -f ($diskSize / 1GB), ($targetEndBytes / 1GB), ($minSafeOffset / 1GB))

Write-Host ""
Write-Host "=========================== 重要风险提示 ===========================" -ForegroundColor Red
Write-Host "  接下来的操作将在重启后彻底清空当前虚拟磁盘中的 Windows 全部数据，" -ForegroundColor Red
Write-Host "  并将整块虚拟磁盘安装为纯单系统 HARMOSX (macOS 15.6.1)！" -ForegroundColor Red
Write-Host "  （重启进入 UEFI 后还会有 5 秒倒计时，按 ESC 可随时取消并返回 Windows）" -ForegroundColor Yellow
Write-Host "====================================================================" -ForegroundColor Red
Write-Host ""
$confirm = Read-Host "确认继续请准确输入 YES 并按回车（其他任意输入取消）"
if ($confirm -cne 'YES') {
    Write-Host "已取消安装，未对磁盘做任何改动。" -ForegroundColor Cyan
    exit 0
}

# 3. Locate or create non-overlapping raw tail staging partition on Disk 0
Write-Host "[3/5] 准备盘尾临时暂存分区..." -ForegroundColor Yellow
$stagePart = $null
$allParts = Get-Partition -DiskNumber 0 | Sort-Object Offset

# Check if a raw/previously-staged partition already exists safely at the tail
foreach ($p in $allParts) {
    if ($p.DriveLetter -or $p.Type -eq 'System' -or $p.Type -eq 'Reserved' -or $p.Type -eq 'Recovery') { continue }
    if ([uint64]$p.Offset -ge $minSafeOffset -and [uint64]$p.Size -ge $payloadBytes -and ([uint64]$p.Offset + $payloadBytes) -le $backupGptStart) {
        $devCheck = "\\.\GLOBALROOT\Device\Harddisk0\Partition$($p.PartitionNumber)"
        $sec0 = [HarmosxNativeStager]::ReadFirstSector($devCheck)
        $isStageMagic = ($sec0 -ne $null -and [System.Text.Encoding]::ASCII.GetString($sec0, 0, 16) -eq 'OSEASYMACOSISO01')
        $vol = Get-Volume -Partition $p -ErrorAction SilentlyContinue
        if ($isStageMagic -or ($vol -and [string]::IsNullOrEmpty($vol.FileSystem))) {
            $stagePart = $p
            Write-Host ("  复用已有尾部暂存分区 Partition {0} (偏移 {1:F2} GiB, 大小 {2:F2} GiB)" -f $p.PartitionNumber, ($p.Offset / 1GB), ($p.Size / 1GB)) -ForegroundColor Green
            break
        }
    }
}

if (-not $stagePart) {
    # Try creating directly in existing unallocated space first
    $stagePart = $null
    try {
        $cand = New-Partition -DiskNumber 0 -Size $requiredStageBytes -ErrorAction Stop
        if ([uint64]$cand.Offset -ge $minSafeOffset -and ([uint64]$cand.Offset + $payloadBytes) -le $backupGptStart) {
            $stagePart = $cand
            Write-Host ("  使用现有未分配空间创建暂存分区 Partition {0} (偏移 {1:F2} GiB)" -f $stagePart.PartitionNumber, ($stagePart.Offset / 1GB)) -ForegroundColor Green
        } else {
            Remove-Partition -InputObject $cand -Confirm:$false
        }
    } catch {
        # No sufficient contiguous unallocated space yet -> shrink C:
    }
}

if (-not $stagePart) {
    $shrinkBytes = $requiredStageBytes + ([uint64]16 * 1024 * 1024)
    $cPart = Get-Partition -DriveLetter C
    $supported = Get-PartitionSupportedSize -DriveLetter C
    $maxShrink = [uint64]$cPart.Size - [uint64]$supported.SizeMin
    if ($maxShrink -lt $shrinkBytes) {
        Write-Host "  当前 C 盘可压缩空间略小，尝试关闭休眠文件 (powercfg /h off) 以释放尾部连续空间..." -ForegroundColor Yellow
        & powercfg.exe /h off | Out-Null
        Start-Sleep -Seconds 1
        $supported = Get-PartitionSupportedSize -DriveLetter C
        $maxShrink = [uint64]$cPart.Size - [uint64]$supported.SizeMin
    }
    if ($maxShrink -lt $shrinkBytes) {
        throw ("C 盘尾部连续可压缩空间不足：需要 {0:F2} GiB，当前仅可压缩 {1:F2} GiB。请清理部分 C 盘文件或在 Oseasy 中分配更大磁盘后重试。" -f ($shrinkBytes / 1GB), ($maxShrink / 1GB))
    }
    $newCSize = [uint64]$cPart.Size - $shrinkBytes
    # Align down to 1 MiB
    $newCSize = $newCSize - ($newCSize % [uint64]1048576)
    $expectedStageOffset = [uint64]$cPart.Offset + $newCSize
    if ($expectedStageOffset -lt $minSafeOffset) {
        throw ("安全拦截：压缩后暂存分区起始偏移 ({0:F2} GiB) 小于安全阈值 ({1:F2} GiB)，已中止操作。" -f ($expectedStageOffset / 1GB), ($minSafeOffset / 1GB))
    }
    Write-Host ("  正在无损压缩 C 盘腾出 {0:F2} GiB 盘尾暂存区..." -f ($shrinkBytes / 1GB))
    Resize-Partition -DriveLetter C -Size $newCSize
    Start-Sleep -Seconds 1
    $stagePart = New-Partition -DiskNumber 0 -Size $requiredStageBytes
    Start-Sleep -Seconds 2
    Write-Host ("  已创建盘尾暂存分区 Partition {0} (偏移 {1:F2} GiB, 大小 {2:F2} GiB)" -f $stagePart.PartitionNumber, ($stagePart.Offset / 1GB), ($stagePart.Size / 1GB)) -ForegroundColor Green
}

if ([uint64]$stagePart.Offset -lt $minSafeOffset -or ([uint64]$stagePart.Offset + $payloadBytes) -gt $backupGptStart) {
    throw "安全拦截：暂存分区范围与前部 macOS 目标区或备份 GPT 重叠！"
}

# 4. Stream payload.bin into raw tail staging partition & verify
Write-Host "[4/5] 正在将安装载荷流式写入盘尾暂存区并校验..." -ForegroundColor Yellow
$stageDev = "\\.\GLOBALROOT\Device\Harddisk0\Partition$($stagePart.PartitionNumber)"
$extent = [HarmosxNativeStager]::GetPartitionExtent($stageDev)
$kernelStartOffset = [uint64]$extent[0]
[HarmosxNativeStager]::StreamPayloadPartsToPartition([string[]]$payloadParts, $stageDev, [long]$stagePart.Offset, [long]$minSafeOffset, $storedHdrCrc)
Write-Host "  盘尾载荷写入及扇区回读校验全部通过！" -ForegroundColor Green

# 5. Stage UEFI installer + iso-anchor.bin on existing ESP & set one-shot BootNext
Write-Host "[5/5] 正在配置一次性 UEFI 安装引导..." -ForegroundColor Yellow
$espLetter = $null
foreach ($ltr in @('S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z')) {
    if (-not (Test-Path "${ltr}:\")) { $espLetter = $ltr; break }
}
if (-not $espLetter) { throw "无可用盘符挂载 EFI 系统分区 (S:-Z: 均已占用)。" }

& mountvol.exe "${espLetter}:" /S
if ($LASTEXITCODE -ne 0) { throw "挂载 EFI 系统分区失败 (mountvol 退出码 $LASTEXITCODE)。" }

try {
    $efiDir = "${espLetter}:\EFI\HARMOSX"
    $anchorDir = "${espLetter}:\EFI\OseasyBoot"
    New-Item -ItemType Directory -Force -Path $efiDir | Out-Null
    New-Item -ItemType Directory -Force -Path $anchorDir | Out-Null

    Copy-Item -LiteralPath $efiPath -Destination (Join-Path $efiDir 'BOOTAA64.EFI') -Force
    $anchorPath = Join-Path $anchorDir 'iso-anchor.bin'
    # flags = 1 (OSEASY_ANCHOR_FLAG_SELF_STAGE)
    [HarmosxNativeStager]::WriteAnchorFile($anchorPath, $kernelStartOffset, $storedHdrCrc, 1)

    # Remove any old HARMOSX installer BCD entries (firmware or bootapp) before creating a fresh firmware entry
    foreach ($enumMode in @('firmware', 'all')) {
        $fwEnum = (& bcdedit.exe /enum $enumMode 2>$null) -join "`n"
        $blocks = $fwEnum -split "`r?`n`r?`n"
        foreach ($blk in $blocks) {
            if ($blk -match 'description\s+HARMOSX Single-OS Installer' -and $blk -match 'identifier\s+(\{[0-9a-fA-F\-]+\})') {
                & bcdedit.exe /delete $Matches[1] 2>$null | Out-Null
            }
        }
    }

    # IMPORTANT: {fwbootmgr} bootsequence requires a firmware boot application copied from {bootmgr}!
    $createOut = (& bcdedit.exe /copy '{bootmgr}' /d "HARMOSX Single-OS Installer" 2>&1) -join " "
    if ($LASTEXITCODE -ne 0 -or $createOut -notmatch '(\{[0-9a-fA-F\-]+\})') {
        throw "创建 UEFI 启动项失败 (bcdedit /copy {bootmgr}): $createOut"
    }
    $guid = $Matches[1]
    $out1 = (& bcdedit.exe /set $guid device "partition=${espLetter}:" 2>&1) -join " "
    if ($LASTEXITCODE -ne 0) { throw "设置 UEFI 启动项 device 失败: $out1" }
    $out2 = (& bcdedit.exe /set $guid path '\EFI\HARMOSX\BOOTAA64.EFI' 2>&1) -join " "
    if ($LASTEXITCODE -ne 0) { throw "设置 UEFI 启动项 path 失败: $out2" }
    $out3 = (& bcdedit.exe /set '{fwbootmgr}' bootsequence $guid 2>&1) -join " "
    if ($LASTEXITCODE -ne 0) { throw "设置一次性 BootNext (bootsequence) 失败: $out3" }
    Write-Host "  已成功写入 UEFI 安装程序、自暂存锚点与一次性引导项 ($guid)！" -ForegroundColor Green
} finally {
    & mountvol.exe "${espLetter}:" /D | Out-Null
}

Write-Host ""
Write-Host "====================================================================" -ForegroundColor Green
Write-Host "  准备全部完成！5 秒后自动重启进入 HARMOSX by MikannQAQ 安装界面！" -ForegroundColor Green
Write-Host "  重启后自动写入单系统 macOS（5 秒倒计时内按 ESC 可取消返回 Windows）。" -ForegroundColor White
Write-Host "====================================================================" -ForegroundColor Green
& shutdown.exe /r /t 5 /c "HARMOSX by MikannQAQ Single-OS macOS Installer"
Start-Sleep -Seconds 10

} catch {
    Write-Host ""
    Write-Host "====================== 安装准备出现错误 ======================" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    if ($_.ScriptStackTrace) {
        Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    }
    Write-Host "==============================================================" -ForegroundColor Red
    Write-Host ""
    Read-Host "按回车键关闭窗口"
    exit 1
}
