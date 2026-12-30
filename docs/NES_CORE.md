# FCEUmm 四端确定性核心说明

四端共享 [`scripts/build-fceumm.sh`](../scripts/build-fceumm.sh) 与 [`probes/fceumm-state-probe.c`](../probes/fceumm-state-probe.c)。来源固定为 `libretro/libretro-fceumm` 提交 `e13f3b02101e8e2a73633dd4f86c5a2ee2def8df`（源码归档 SHA-256 `1db43e7982549d60460e821f48532d140cdf3268658ee68aadea96cd1e27a17a`）。

## 统一构建参数

- `GIT_VERSION=" e13f3b0210"`、`HAVE_NTSC=1`、`HAVE_HDPACK=0`、`WANT_32BPP=1`、`DEBUG=0`
- `-fsigned-char -fno-fast-math -ffp-contract=off`
- 桌面端编译后在临时目录运行 `fceumm-state-probe.c`（660 帧合成卡带，核对 `initial.bin`、`checkpoints.bin` 与 `av.bin` 的 SHA-256），确认一致后原子写入输出目录并写入 `licenses/fceumm/{source.tgz,build.txt,core.sha256,...}`。

## 构建命令

```bash
bash scripts/build-cores-macos.sh fceumm
bash scripts/build-cores-linux.sh fceumm
pwsh ./scripts/build-cores-windows.ps1 -Filter fceumm
bash scripts/build-cores-android.sh dist/android/jniLibs dist/android/assets fceumm
```

真机对比验证（需连接 ARM64 Android 设备与设置 `ANDROID_NDK_HOME`）：

```bash
bash scripts/test-fceumm-android.sh
```
