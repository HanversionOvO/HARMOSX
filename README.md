<div align="center">

# HARMOSX

**在鸿蒙电脑 / 鸿蒙平板（HarmonyOS PC / MatePad Edge）原版 Oseasy 虚拟机中一键安装纯单系统 ARM64 macOS 15.6.1 (Sequoia)**

*by MikannQAQ*

<p>
  <img alt="Host" src="https://img.shields.io/badge/Host-HarmonyOS%20PC%20(Kirin%20ARM64)-0A59F7?style=flat-square" />
  <img alt="Guest" src="https://img.shields.io/badge/Guest-macOS%2015.6.1%20(24G90)%20ARM64-000000?style=flat-square" />
  <img alt="VM" src="https://img.shields.io/badge/VM-Oseasy%20(StratoVirt%20HMV)-FF6A00?style=flat-square" />
  <img alt="Install" src="https://img.shields.io/badge/Install-Direct%20ISO%20%2F%20Zero--USB-2EA44F?style=flat-square" />
</p>

<img src="images/harmosx-boot-preview.png" alt="HARMOSX by MikannQAQ Boot Splash" width="760" />

</div>

---

## 简介

**HARMOSX** 是为鸿蒙电脑（MateBook Pro）与鸿蒙平板（MatePad Edge 等）原版 **Oseasy 虚拟机**打造的 **纯单系统 ARM64 macOS 15.6.1 (`24G90`)** 安装方案，现已同时支持 **Oseasy 本地镜像直接导入（无需先装 Windows）** 与 **Windows 虚拟机内一键零 U 盘替换**：

- **全程零 U 盘 / 零开发者模式 / 零修改鸿蒙宿主**：不改 Oseasy、不改系统服务，装完是 100% 纯单系统 macOS。
- **全核数动态自适应（`1 / 2 / 4 / 6 / 8 / 8+` 核全兼容）**：引导器在进入 macOS 内核前自动读取 ACPI `MADT` 并硬件扫描 GICv3 `GICR_TYPER.Last`，按虚拟机真实核数与 MPIDR 动态裁剪 DeviceTree，彻底修复 MatePad Edge / MateBook Pro 等 **6 核或 4 核虚拟机** 的 GICv3 `CPU count > redistributor count` 内核 panic（Issue #1）。
- **Oseasy 本地 ISO 极速直装 + 自动识别「安装成功」**：
  - 全新优化的 UEFI 安装器（16 MiB 顺序预读缓存 + 8 MiB 合并写入 + slicing-by-8 CRC32），约 **1 分钟** 完成全盘写入并自动重启；
  - 内置新版原生 `oseasy-network-agent`，开机即向 Oseasy 宿主发送 `BootComplete` / `GuestSessionChange` / `UnmountUnattend` 信号，**自动将 Oseasy 虚拟机状态从安装中切换为「已安装/正常运行」并自动弹出安装光盘**（关机不再提示「安装失败」）。
- **NAT / 桥接双模自动联网**：同时适配 Oseasy 默认 **NAT 模式**（自动同步宿主 DNS、自动探测 `172.16.100.1` 启用 `172.16.100.2/24`）与 **桥接模式**（原生 DHCP + MAC/IPv4 上报），Safari / App Store / iCloud 开箱即通。
- **开箱即用的全套驱动与硬件能力**：
  - **2048 MB（2 GB）SVGA ↔ Metal 图形加速**：动态读取 SVGA PCI BAR（同时兼容本地 ISO 与 Windows 引导 PCI 布局），支持毛玻璃透明与显存回收；
  - **原生音频输出与麦克风**：`OseasyAudio` 声卡驱动 + 24 MHz 音频时基适配；
  - **多点触控板 + USB 键盘中英文防抖**：修复中英文切换回弹；
  - **动态硬件信息与 Apple 账户**：自动同步宿主设备名称/芯片/显卡信息、前台 NTP 校时、完整 FairPlay 与选择性 VMM 隐藏，可正常登录 iCloud / App Store；
  - **出厂纯净零个人数据**：首次开机进入原生 macOS 设置助理，后台自动把 APFS 无损扩容至 **100% 虚拟磁盘容量**（自动适配 `64 GiB – 2 TiB`）；
  - **纯黑 OLED Retina 引导画面**：开机显示 **`HARMOSX by MikannQAQ`** 与平滑圆角白条进度，**完整保留 macOS 原生苹果 `` Logo**。

---

## 下载地址与文件清单

**`v1.0.1` 推荐使用 Oseasy 本地直装 ISO**（无需先装 Windows，直接导入安装）：

- **`v1.0.1` 直装 ISO 镜像下载（QQ 文件分卷，推荐）**：https://qfile.qq.com/q/aexbQbiNI4
- **GitHub Releases（更新日志与校验值）**：https://github.com/HanversionOvO/HARMOSX/releases
- **GitCode 镜像仓库**：https://gitcode.com/MikannQAQ/HARMOSX

| 文件 | 位置 | 说明 |
| :--- | :--- | :--- |
| `winpe-HARMOSX-v1.0.1.zip.001` ~ `.003` | **QQ 文件直链** | 分卷压缩包（`< 5 GB`/卷），解压 `.001` 即得可直接导入 Oseasy 的 `winpe-HARMOSX-v1.0.1.iso`（`13.55 GB`） |
| `合成 Oseasy 直装 ISO.cmd` / `make-winpe-iso.sh` | 本仓库 | （可选）如使用分片构建，可将 `payload.bin.001~007` + `winpe-iso-prefix/suffix.bin` 合成为同一 ISO |
| `一键安装 HARMOSX 单系统.cmd` | 本仓库 | （可选）Windows 虚拟机内原地替换一键提权启动入口 |
| `install-harmosx.ps1` | 本仓库 | （可选）Windows 内流式写入盘尾暂存区并设置一次性 UEFI 引导 |
| `BOOTAA64.EFI` | 本仓库 | ARM64 UEFI 单系统极速安装器（`74,240 B`） |
| `manifest.json` | 本仓库 | 全文件及分片 `SHA-256` 校验清单 |

---

## 安装方式

### 方式一：Oseasy 本地镜像直接安装（推荐，无需先装 Windows！）

1. 从 **QQ 文件直链**（https://qfile.qq.com/q/aexbQbiNI4）下载全部 3 个分卷（`winpe-HARMOSX-v1.0.1.zip.001` ~ `.003`）放到同一文件夹；
2. 使用 7-Zip / WinRAR 等解压工具解压 `.001`，得到 `13.55 GB` 的 **`winpe-HARMOSX-v1.0.1.iso`**（**请勿修改开头的 `winpe` 文件名前缀**）；
3. 把 `winpe-HARMOSX-v1.0.1.iso` 放到鸿蒙设备的 **下载（Download）** 文件夹；
4. 打开原版 **Oseasy 虚拟机** → **新建虚拟机** → 选择 **导入本地镜像** → 选中 `winpe-HARMOSX-v1.0.1.iso`：
   - **CPU**：任意核数（`4 / 6 / 8` 核全自动适配）；
   - **内存**：建议 **`8 GB` 及以上**；
   - **磁盘**：最低 `64 GiB`，强烈建议 **`128 GiB` 及以上**。
5. 启动虚拟机后：
   - UEFI 安装器会在约 **1 分钟** 内自动刷写完整个单系统 macOS 并自动重启；
   - 进入 macOS 首次设置助理时，后台守护进程会自动向 Oseasy 上报「安装完成」并自动配置好 NAT 联网；
   - 走完设置助理进入桌面即可正常使用、联网与开关机（首次关机后 Oseasy 会自动弹出安装 ISO，之后每次开机均直接全屏 Retina 启动 macOS）。

### 方式二：已有 Windows 虚拟机内一键零 U 盘原地替换（适合旧版分片方式）

如使用 `v1.0.1` 的 `payload.bin.001` ~ `.007` 分片，将其与本仓库文件放到 Windows 虚拟机桌面同一文件夹，双击 **`一键安装 HARMOSX 单系统.cmd`**，输入 **`YES`** 回车即可全自动原地替换。

---

## 常见问题（FAQ）

- **Q：从 `v1.0.0` 升级到 `v1.0.1` 需要重新下载全部分片吗？**  
  A：**需要。** `v1.0.1` 同时升级了 UEFI 引导器（全核数自适应 + 动态 SVGA BAR）以及 APFS 系统盘内的 `oseasy-network-agent`（自动识别 Oseasy 安装完成 + NAT/桥接双模联网），请完整下载 `v1.0.1` 的 `payload.bin.001 ~ 007` 并按 `SHA256SUMS.txt` 核验。
- **Q：为什么直装 ISO 文件名必须保留 `winpe` 开头？**  
  A：Oseasy 本地镜像导入入口会校验 ISO 文件名前缀，保留 `winpe-` 开头即可原生通过校验并直接引导 UEFI 安装器。
- **Q：安装完首次进桌面时如果短暂弹出「此电脑无法读取您连接的磁盘」正常吗？**  
  A：正常。那是安装阶段尚未弹出的安装 ISO 光盘，点击忽略即可；完成一次正常关机再开机后，Oseasy 会自动卸载该光盘，之后不再弹出。
- **Q：如何核验文件完整性？**  
  A：可在 Windows PowerShell 中运行 `Get-FileHash payload.bin.00* -Algorithm SHA256`（或 `sha256sum`），与 Release 中的 `SHA256SUMS.txt` 或本仓库 `manifest.json` 逐一核对。

---

## 免责声明与协议

- 本项目仅供操作系统与虚拟化技术学习交流使用；Apple、macOS、iCloud 归 Apple Inc. 所有；HarmonyOS 归华为技术有限公司所有；Oseasy 归武汉噢易云计算股份有限公司所有。
- 本仓库脚本与安装器遵循 [MIT License](LICENSE)。
