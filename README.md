# RetroBoxCore

RetroBox 统一核心维护与跨端构建仓库（覆盖 **26 款 Libretro 核心 / 28 个平台 / 4 大目标端**）：

- **桌面端**：macOS Apple Silicon (`arm64`)、Windows (`x86_64`)、Linux (`x86_64`, `GLIBC <= 2.35`)
- **移动端**：Android (`arm64-v8a`, API 26+, `c++_static`, `16 KiB` ELF 页对齐)

所有上游核心源码均以 **Git Submodule** 统一挂载于 `cores/`，本地补丁集中维护于 `patches/<core>/`，锁定输入清单位于 `manifests/`，并统一输出到 `dist/<target>/` 供同级 `../RetroBox`（或通过 `RETROBOX_CORE_DIR` 指定）直接消费与打包。

## 目录结构

```text
RetroBoxCore/
├── .gitmodules                 # 27 个锁定 Git Submodule（cores/<name>）
├── manifests/
│   ├── cores.json              # 全核心元数据、提交锁定、补丁顺序与目标端映射
│   └── core-inputs-v1.json     # 桌面端 61 项 Buildbot 审核输入 SHA-256 锁
├── cores/<name>/               # 上游核心 Git Submodules（构建时隔离复制到 build/，不污染子模块）
├── patches/<core>/             # RetroBox 自研补丁序列（30 项）
├── assets/freebios/            # 洁净开源 NDS FreeBIOS（BSD-2-Clause）
├── probes/fceumm-state-probe.c # FCEUmm 660 帧确定性状态与音画探针
├── scripts/
│   ├── sync-submodules.sh      # 按需浅克隆/更新指定或全部子模块
│   ├── build-cores.sh          # 统一构建调度入口（macos / linux / android / source）
│   ├── build-cores-macos.sh    # macOS arm64 装配（Buildbot + 源码补丁 + MoltenVK + JRE + PPSSPP assets）
│   ├── build-cores-linux.sh    # Linux x86_64 装配（+ ELF / GLIBC <= 2.35 审计）
│   ├── build-cores-windows.ps1 # Windows x86_64 装配（+ dumpbin 依赖审计）
│   ├── build-cores-android.sh  # Android arm64-v8a 全 26 核心源码构建 + DEX + 许可/source.tgz 归档
│   ├── build-cores-source.sh   # macOS 全核心本地子模块源码直编脚本
│   ├── build-fceumm.sh         # 四端共用 FCEUmm 确定性源码构建与探针验证
│   ├── build-citra-vulkan.sh   # macOS Citra Vulkan/MoltenVK 补丁版构建
│   ├── core_inputs.py          # Buildbot 来源锁下载与双层 SHA-256 校验
│   ├── core_snapshot.py        # 候选来源锁生成器
│   ├── core_provenance.py      # 构建溯源清单 core-build-v1.json 与跨端产物审计
│   └── verify-submodules.py    # 离线核对 manifests/cores.json、.gitmodules 与 patches/ 一致性
├── dist/                       # 本机输出与缓存的预编译核心/资产目录（不入库）
├── cache/                      # core-inputs 与 Android 源码缓存（不入库）
├── docs/                       # CORES.md、NES_CORE.md 等核心文档
└── .github/workflows/          # lint、core-snapshot、cores-ci、release-cores 工作流
```

## 快速开始

### 1. 同步子模块

```bash
# 仅同步某个核心子模块（推荐，避免一次性拉取全部数 GB 子模块）
bash scripts/sync-submodules.sh citra --recursive

# 同步全部 27 个核心子模块顶层源码（加 --recursive 拉取所有嵌套依赖）
bash scripts/sync-submodules.sh all
```

### 2. 构建与装配目标端核心

```bash
# macOS (Apple Silicon) 全 26 枚核心 + MoltenVK + JRE + PPSSPP/assets -> dist/macos/
BUILD_VITA3K=1 BUILD_CEMU=1 BUILD_CITRA_VULKAN=1 bash scripts/build-cores-macos.sh all

# Linux (x86_64) -> dist/linux-x86_64/
FETCH_BUILDBOT=1 BUILD_VITA3K=1 BUILD_CEMU=1 bash scripts/build-cores-linux.sh all

# Windows (x86_64, PowerShell) -> dist/windows-x86_64/
./scripts/build-cores-windows.ps1 -Filter all -FetchBuildbot -BuildVita3k -BuildCemu -CleanBuildDirs

# Android (arm64-v8a) -> dist/android/{jniLibs,assets}/
bash scripts/build-cores-android.sh dist/android/jniLibs dist/android/assets
```

### 3. 与 `RetroBox` 主仓联动

`RetroBox` 默认优先发现同级 `../RetroBoxCore`（或环境变量 `RETROBOX_CORE_DIR`）：
- **开发运行/测试**：`RetroBox/crates/retrobox-platform` 与 `retrobox-video` 自动读取 `RetroBoxCore/dist/<os>/` 下的核心动态库、`libMoltenVK.dylib` 与 `assets/freebios/`。
- **桌面/Android 打包**：`RetroBox/prototype/scripts/{build-macos,build-linux,package-*}.sh`、`build-windows.ps1` 及 `RetroBox/platforms/android/app/build.gradle` 优先从 `RetroBoxCore` 拉取/构建核心并复用其 `dist/` 产物；若未检出 `RetroBoxCore`，仍安全回退到 `RetroBox` 仓内兼容路径。

## 开源许可

本仓库脚本与清单采用 **GNU General Public License v3.0 ([LICENSE](./LICENSE))** 发布；各 Libretro 核心、MoltenVK、Temurin JRE 与 FreeBIOS 的上游许可及源代码归档要求详见 [THIRD_PARTY.md](./THIRD_PARTY.md) 与 [docs/CORES.md](./docs/CORES.md)。
