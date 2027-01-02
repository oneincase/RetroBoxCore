# RetroBoxCore 核心构建与多平台说明

本文迁移并统一维护原 `RetroBox/prototype/CORES.md` 中的全部多平台核心架构、补丁说明、BIOS 要求与构建规范。

## 目录与维护规范

- **单一事实来源**：[`manifests/cores.json`](../manifests/cores.json) 定义 27 个 Git Submodule（覆盖 26 款核心、28 个主机/掌机/街机/Web/Java 平台），`.gitmodules` 锁定上游仓库地址与提交哈希。
- **净树构建原则**：构建脚本绝不直接在 `cores/<name>/` 子模块目录内打补丁或产出构建垃圾，而是将纯净源码（或已验证归档）复制/归档到 `build/` 临时工作区后应用 `patches/<core>/*.patch` 再编译，保证 `git submodule status` 始终洁净。
- **桌面端来源锁**：[`manifests/core-inputs-v1.json`](../manifests/core-inputs-v1.json) 锁定 61 项 Buildbot 压缩包与成员 SHA-256，由 `scripts/core_snapshot.py` 审核生成、`scripts/core_inputs.py` 双重校验并缓存到 `cache/core-inputs/`（可用 `RETROBOX_CORE_CACHE` 覆盖）。
- **产出国与溯源**：所有构建输出至 `dist/<target>/`（`macos`、`windows-x86_64`、`linux-x86_64`、`android/{jniLibs,assets}`），并生成 `licenses/core-build-v1.json` 与 `CORES-PROVENANCE.txt`。

## 核心与子模块矩阵

| 核心 (`cores/<id>`) | 平台 | 桌面输出 | Android 输出 | 上游仓库 | 许可证 |
|---|---|---|---|---|---|
| `fceumm` | `nes` | `fceumm_libretro` | `libfceumm_libretro.so` | `libretro/libretro-fceumm` | GPL-2.0 |
| `gambatte` | `gb` | `gambatte_libretro` | `libgambatte_libretro.so` | `libretro/Gambatte-libretro` | GPL-2.0 |
| `mgba` | `gba` | `mgba_libretro` | `libmgba_libretro.so` | `libretro/mgba` | MPL-2.0 |
| `snes9x` | `snes` | `snes9x_libretro` | `libsnes9x_libretro.so` | `libretro/snes9x` | Snes9x 非商业 |
| `genesis_plus_gx` | `megadrive`/`segacd`/`sms`/`gg` | `genesis_plus_gx_libretro` | `libgenesis_plus_gx_libretro.so` | `libretro/Genesis-Plus-GX` | GPGX 非商业 |
| `picodrive` | `32x` | `picodrive_libretro` | `libpicodrive_libretro.so` | `libretro/picodrive` | PicoDrive 非商业 |
| `mednafen_saturn` | `saturn` | `mednafen_saturn_libretro` | `libmednafen_saturn_libretro.so` | `libretro/beetle-saturn-libretro` | GPL-2.0 |
| `mednafen_pcfx` | `pcfx` | `mednafen_pcfx_libretro` | `libmednafen_pcfx_libretro.so` | `libretro/beetle-pcfx-libretro` | GPL-2.0 |
| `mednafen_pce` | `pce` | `mednafen_pce_libretro` | `libmednafen_pce_libretro.so` | `libretro/beetle-pce-libretro` | GPL-2.0 |
| `stella2014` | `atari2600` | `stella2014_libretro` | `libstella2014_libretro.so` | `libretro/stella2014-libretro` | GPL-2.0 |
| `mednafen_wswan` | `wonderswan` | `mednafen_wswan_libretro` | `libmednafen_wswan_libretro.so` | `libretro/beetle-wswan-libretro` | GPL-2.0 |
| `mednafen_ngp` | `ngp` | `mednafen_ngp_libretro` | `libmednafen_ngp_libretro.so` | `libretro/beetle-ngp-libretro` | GPL-2.0 |
| `fbneo` | `arcade` | `fbneo_libretro` | `libfbneo_libretro.so` | `libretro/FBNeo` | FBNeo 非商业 |
| `mame2003_plus` | `arcade` (备选) | `mame2003_plus_libretro` | `libmame2003_plus_libretro.so` | `libretro/mame2003-plus-libretro` | MAME 开源 |
| `mupen64plus_next` | `n64` | `mupen64plus_next_libretro` | `libmupen64plus_next_libretro.so` | `libretro/mupen64plus-libretro-nx` | GPL-2.0 |
| `pcsx_rearmed` | `ps1` | `pcsx_rearmed_libretro` | `libpcsx_rearmed_libretro.so` | `libretro/pcsx_rearmed` | GPL-3.0 |
| `melonds` | `nds` | `melonds_libretro` | `libmelonds_libretro.so` | `libretro/melonds` | GPL-3.0 |
| `ppsspp` | `psp` | `ppsspp_libretro` | `libppsspp_libretro.so` | `libretro/ppsspp` | GPL-2.0+ |
| `parallel_dc` / `flycast` | `dreamcast` | `parallel_dc_libretro` | `libflycast_libretro.so` | `libretro/parallel-dc` / `flyinghead/flycast` | GPL-2.0 |
| `dolphin` | `gc` | `dolphin_libretro` | `libdolphin_libretro.so` | `libretro/dolphin` | GPL-2.0+ |
| `citra` | `3ds` | `citra_libretro` | `libcitra_libretro.so` | `libretro/citra` | GPL-2.0+ |
| `pcsx2` | `ps2` | `pcsx2_libretro` | `libpcsx2_libretro.so` | `libretro/parallel-ps2` | GPL-3.0 |
| `cemu` | `wiiu` | `cemu_libretro` | `libcemu_libretro.so` | `libretro/parallel-gx2` | MPL-2.0 |
| `vita3k` | `psv` | `vita3k_libretro` | `libvita3k_libretro.so` | `WizzardSK/vita3k-libretro` | GPL-2.0+ |
| `ruffle` | `flash` | `ruffle_libretro` | `libruffle_libretro.so` | `JesseTG/ruffle_libretro` | MIT / Apache-2.0 |
| `freej2me` | `java` | `freej2me_libretro` | `libfreej2me_libretro.so` | `hex007/freej2me` | GPL-3.0 |

## 本地自研补丁序列 (`patches/`)

- **Cemu / ParaLLEl GX2 (`patches/cemu/`)**：`01-metal-headless`、`02-metal-backend`、`03-metal-fragcoord-and-respack`、`04-addon-titles`、`05-macos-perf`、`06-runtime-mods`、`07-shader-warmup`、`08-macos-idle`、`08-android-perf`。
- **Citra (`patches/citra/`)**：`macos-vulkan`、`queue`、`validation`、`savestate`、`devicelost`、`d16rg8`、`swshaders`、`reload3ds`、`resscale`、`hwasync`、`syncpresent`、`android-resize`。
- **FBNeo (`patches/fbneo/`)**：`fbneo-neomahjong-dip-offset.patch`。
- **FreeJ2ME (`patches/freej2me/`)**：`freej2me-macos.patch`、`freej2me-jdk9-compat.patch`、`freej2me-hide-dock.patch`、`freej2me-android.patch`。
- **Ruffle (`patches/ruffle/`)**：`ruffle-libretro-wgpu-core-vulkan.patch`、`ruffle-libretro-navigator.patch`、`ruffle-libretro-audio.patch`、`ruffle-libretro-android.patch`。
- **Vita3K (`patches/vita3k/`)**：`vita3k-libretro-macos-texture-cache.patch`、`vita3k-libretro-ranges-contains.patch`、`vita3k-libretro-android.patch`。

## 平台编译与审计命令

- **FCEUmm 确定性发行验证**：详见 [NES_CORE.md](./NES_CORE.md)。
- **macOS**：`otool -L` 禁止链接 Homebrew 绝对路径动态库，`ruffle_libretro.dylib` 通过 `scripts/fix-macho-string-align.py` 修复 `LC_SYMTAB` 对齐并重新 ad-hoc 签名。
- **Linux**：`readelf -d` / `readelf -V` 审计动态依赖及 `GLIBC <= 2.35`，Dolphin 所需 `libstdc++.so.6` (`GLIBCXX_3.4.31`) 通过 `scripts/stage-linux-runtime.sh` 提取打包。
- **Windows**：`dumpbin /DEPENDENTS` 审计禁止隐式依赖未随包 MinGW/MSYS2 运行库。
- **Android**：`ndk-build` / `CMake` 统一启用 NDK `30.0.16248370`、`android-26`、`c++_static` 与 `-Wl,-z,max-page-size=16384`，并将全量 `source.tgz`、补丁与许可文本写入 `dist/android/assets/licenses/`。
