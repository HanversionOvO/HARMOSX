<div align="center">

# HARMOSX

**在鸿蒙电脑（HarmonyOS PC）原版 Oseasy 虚拟机中一键安装纯单系统 ARM64 macOS 15.6.1 (Sequoia)**

*by MikannQAQ*

<p>
  <img alt="Host" src="https://img.shields.io/badge/Host-HarmonyOS%20PC%20(Kirin%20ARM64)-0A59F7?style=flat-square" />
  <img alt="Guest" src="https://img.shields.io/badge/Guest-macOS%2015.6.1%20(24G90)%20ARM64-000000?style=flat-square" />
  <img alt="VM" src="https://img.shields.io/badge/VM-Oseasy%20(StratoVirt%20HMV)-FF6A00?style=flat-square" />
  <img alt="Install" src="https://img.shields.io/badge/Install-Zero--USB%20One--Click-2EA44F?style=flat-square" />
</p>

<img src="images/harmosx-boot-preview.png" alt="HARMOSX by MikannQAQ Boot Splash" width="760" />

</div>

---

## 简介

**HARMOSX** 是为鸿蒙电脑（如 HUAWEI MateBook Pro）原版 **Oseasy 虚拟机**打造的 **零 U 盘、纯单系统 macOS 15.6.1 (`24G90`)** 安装套件：

- **全程零 U 盘 / 零开发者模式 / 零修改鸿蒙宿主**：不改 Oseasy、不改系统服务，通过盘尾自暂存机制把虚拟机一键原地替换为纯单系统 macOS（装完不留 Windows 分区）。
- **纯原生 ARM64 硬件虚拟化（HMV）+ 全核数自适应**：无 CPU 模拟 / 无 JIT，性能直接跑在麒麟硬件虚拟化之上；引导器自动探测 ACPI MADT 与 GICv3 真实核数（`4 / 6 / 8` 核全自动适配，兼容 MateBook Pro 默认 6 核/8 核与 MatePad Edge 6 核锁定配置）。
- **开箱即用的全套驱动与硬件能力**：
  - **2048 MB（2 GB）SVGA ↔ Metal 图形加速**：桌面流畅、支持毛玻璃透明与多应用显存回收；
  - **原生音频输出与麦克风**：`OseasyAudio` 声卡驱动 + 24 MHz 音频时基适配；
  - **多点触控板 + USB 键盘中英文防抖**：修复中英文切换回弹；
  - **动态硬件信息与网络**：自动同步宿主设备名称/芯片/显卡信息、动态 MAC 上报与前台 NTP 校时；
  - **Apple 账户 / iCloud / App Store**：内置完整 FairPlay 密钥派生与选择性 VMM 隐藏，可正常登录；
  - **出厂纯净零个人数据**：首次开机直接进入原生 macOS 设置助理，并在后台自动把 APFS 扩容至 **100% 虚拟磁盘容量**（自动适配 `64 GiB – 2 TiB`）；
  - **纯黑 OLED Retina 引导画面**：开机显示 **`HARMOSX by MikannQAQ`** 与平滑圆角白条进度，**完整保留 macOS 原生苹果 `` Logo**。

---

## 文件清单

本仓库仅包含安装脚本与 UEFI 安装器（约 `150 KiB`），系统载荷分片位于 **Releases** 页面（国内推荐 GitCode，海外推荐 GitHub）：

- **GitCode Releases（国内高速）**：https://gitcode.com/MikannQAQ/HARMOSX/releases
- **GitHub Releases**：https://github.com/HanversionOvO/HARMOSX/releases

| 文件 | 位置 | 说明 |
| :--- | :--- | :--- |
| `一键安装 HARMOSX 单系统.cmd` | 本仓库 | 一键提权启动入口 |
| `install-harmosx.ps1` | 本仓库 | 自动识别单文件 `payload.bin` 或分片 `payload.bin.001 ~ 007`，无感流式写入盘尾暂存区并设置一次性 UEFI 引导 |
| `BOOTAA64.EFI` | 本仓库 | ARM64 UEFI 单系统自动安装器（`HARMOSX by MikannQAQ` 图形界面 + 逐块 LZ4 解压 + CRC32 校验） |
| `manifest.json` | 本仓库 | 全文件及分片 `SHA-256` 校验清单 |
| `payload.bin.001` ~ `payload.bin.007` | **Releases 页面** | 7 个 `1900 MiB` 分片（总计 `12.62 GiB`），**无需手动合并、无需装 7-Zip** |

---

## 一键安装步骤

### 1. 准备基础虚拟机
在鸿蒙电脑打开原版 **Oseasy 虚拟机**，选择 **「从 Microsoft 下载并安装 Windows」** 创建并进入基础 Windows 11 ARM64 桌面：
- **CPU**：`4 / 6 / 8` 核全自动适配（推荐 `6` 或 `8` 核）；
- **磁盘大小**：最低 `64 GiB`，强烈建议 **`128 GiB` 及以上**（支持最高 `2 TiB`，装完自动占满整盘）；
- **内存**：建议 **`8 GB` 及以上**。

### 2. 下载并放置文件到同一文件夹
1. 下载本仓库全部文件（点击右上角 `Code → Download ZIP` 并解压，得到文件夹 `HARMOSX`）。
2. 打开 **[GitCode Releases](https://gitcode.com/MikannQAQ/HARMOSX/releases)**（国内高速）或 **[GitHub Releases](https://github.com/HanversionOvO/HARMOSX/releases)** 页面，下载全部 7 个分片文件 **`payload.bin.001` ~ `payload.bin.007`**（或网盘单文件版 `payload.bin`），**直接放进刚才解压出来的同一个文件夹里**（不需要合并！）。
3. 将整个文件夹通过 Oseasy 共享文件夹**复制到 Windows 虚拟机桌面**（请勿直接在共享网络盘中运行）。

确认桌面文件夹里至少包含以下文件：
```text
HARMOSX/
├── 一键安装 HARMOSX 单系统.cmd
├── install-harmosx.ps1
├── BOOTAA64.EFI
├── payload.bin.001
├── payload.bin.002
├── ...
└── payload.bin.007
```

### 3. 双击一键安装
1. 双击 **`一键安装 HARMOSX 单系统.cmd`**，在弹窗中点击 **「是」** 允许管理员权限。
2. 确认提示后输入 **`YES`** 并按回车：
   - 安装器会自动校验载荷头部与总大小（若漏下或未下完某个分片会立即提示）；
   - 自动无损压缩 C 盘尾部腾出暂存区，直接顺序流式写入 `payload.bin.001 ~ 007`（速率约 `400–500 MiB/s`，约 30 秒完成）并回读校验；
   - 自动配置一次性 UEFI 引导并倒计时 5 秒重启。
3. **自动安装单系统 macOS**：
   - 重启后自动进入纯黑 Retina **`HARMOSX by MikannQAQ`** UEFI 安装界面（前 5 秒内按 `ESC` 可取消并安全返回 Windows）；
   - 进度条自动完成 `512 MiB ESP + 22 GiB APFS` 写入与逐块 CRC32 校验，随后**原子重写整盘 GPT**（彻底抹除原 Windows 与尾部暂存区）；
   - 自动重启进入 **`HARMOSX by MikannQAQ`** 进度条 → 原生苹果 `` Logo → **macOS 15.6.1 初次设置助理**，首次开机后台自动将 APFS 无损扩容至 100% 虚拟磁盘空间。

---

## 常见问题（FAQ）

- **Q：下载了 7 个 `payload.bin.001 ~ 007`，需要用 7-Zip 或 `copy /b` 合并吗？**  
  A：**不需要！** `install-harmosx.ps1` 原生支持跨分片流式读取，直接放进同一个目录双击安装即可，还能省下 13 GB 临时合并空间。
- **Q：为什么不在 Oseasy 里直接选「导入本地 ISO」？**  
  A：鸿蒙系统服务 `vm_manager` 在新建虚拟机接口仅放行官方 Windows 11 ARM64 ISO（导入其他系统 ISO 会报 `1005700071`）。采用本套件的盘尾自暂存方案无需任何 U 盘或宿主修改，安装结束后同样是 100% 纯单系统 macOS。
- **Q：报错提示 C 盘可压缩空间不足怎么办？**  
  A：在全新创建的 `128 GiB` Windows 虚拟机中通常有 80+ GiB 可压缩空间；如果是旧 Windows 虚拟机，请先清理部分 C 盘文件或在 Oseasy 中扩容磁盘后重试。
- **Q：从 `v1.0.0` 升级到 `v1.0.1` 需要重新下载全部 7 个分片吗？**  
  A：**不需要！** `v1.0.1` 仅更新了引导加载器，`payload.bin.002 ~ 007` 与 `v1.0.0` 逐字节完全一致，只需重新下载新的 `payload.bin.001` 覆盖即可。
- **Q：安装脚本写盘或重启时被 Windows Update 打断怎么办？**  
  A：新建 Windows 虚拟机首次联网后可能触发后台自动更新重启；若被抢先重启，只需待其完成（或在服务里暂停 Windows Update）后再次双击 `一键安装 HARMOSX 单系统.cmd` 重跑即可。
- **Q：如何核验分片完整性？**  
  A：可在 Windows PowerShell 中运行 `Get-FileHash payload.bin.00* -Algorithm SHA256`，与 Release 中的 `SHA256SUMS.txt` 或本仓库 `manifest.json` 逐一核对。

---

## 免责声明与协议

- 本项目仅供操作系统与虚拟化技术学习交流使用；Apple、macOS、iCloud 归 Apple Inc. 所有；HarmonyOS 归华为技术有限公司所有；Oseasy 归武汉噢易云计算股份有限公司所有。
- 本仓库脚本与安装器遵循 [MIT License](LICENSE)。
