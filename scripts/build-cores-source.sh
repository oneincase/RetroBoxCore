#!/usr/bin/env bash
# Full source build for all macOS arm64 Libretro cores from RetroBoxCore Git submodules.
# Usage: scripts/build-cores-source.sh [core_name...] (defaults to all)
# Staging happens inside build/macos-source/ so cores/<name> submodules remain untouched.
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
STAGE="$ROOT/build/macos-source"
OUT="${OUT_DIR:-$ROOT/dist/macos}"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"
mkdir -p "$STAGE" "$OUT"

declare -a CORES=(
  "fceumm|fceumm_libretro.dylib|0"
  "gambatte|gambatte_libretro.dylib|0"
  "mgba|mgba_libretro.dylib|0"
  "snes9x|snes9x_libretro.dylib|0"
  "genesis_plus_gx|genesis_plus_gx_libretro.dylib|0"
  "mednafen_pce|mednafen_pce_libretro.dylib|0"
  "fbneo|fbneo_libretro.dylib|0"
  "mame2003_plus|mame2003_plus_libretro.dylib|0"
  "pcsx_rearmed|pcsx_rearmed_libretro.dylib|1"
  "ppsspp|ppsspp_libretro.dylib|1"
  "beetle_wswan|mednafen_wswan_libretro.dylib|0"
  "mednafen_ngp|mednafen_ngp_libretro.dylib|0"
  "mednafen_pcfx|mednafen_pcfx_libretro.dylib|0"
  "mednafen_saturn|mednafen_saturn_libretro.dylib|0"
  "stella2014|stella2014_libretro.dylib|0"
  "mupen64plus_next|mupen64plus_next_libretro.dylib|0"
  "parallel_dc|parallel_dc_libretro.dylib|0"
  "picodrive|picodrive_libretro.dylib|1"
  "dolphin|dolphin_libretro.dylib|1"
  "pcsx2|pcsx2_libretro.dylib|1"
  "ruffle|ruffle_libretro.dylib|1"
  "freej2me|freej2me_libretro.dylib|0"
)

WANT=("$@")
if [ ${#WANT[@]} -eq 0 ]; then
  WANT=($(for c in "${CORES[@]}"; do echo "${c%%|*}"; done))
fi

FAILED=()
for entry in "${CORES[@]}"; do
  IFS='|' read -r name dylib rec <<<"$entry"
  sub="$name"
  [ "$name" = "beetle_wswan" ] && sub="mednafen_wswan"

  skip=true
  for w in "${WANT[@]}"; do
    if [ "$w" = "$name" ] || [ "$w" = "$sub" ]; then skip=false; fi
  done
  $skip && continue

  if [ "$name" = "fceumm" ]; then
    bash "$SCRIPT_DIR/build-fceumm.sh" macos "$OUT" "$OUT/licenses" || FAILED+=("fceumm")
    continue
  fi

  echo "=== [$sub] sync submodule & stage clean source"
  if [ "$rec" = "1" ]; then
    bash "$SCRIPT_DIR/sync-submodules.sh" "$sub" --recursive || { FAILED+=("$sub(sync)"); continue; }
  else
    bash "$SCRIPT_DIR/sync-submodules.sh" "$sub" || { FAILED+=("$sub(sync)"); continue; }
  fi
  SRC="$STAGE/$sub"
  rm -rf "$SRC"
  mkdir -p "$SRC"
  tar -cf - -C "$ROOT/cores/$sub" --exclude=".git" --exclude="build-*" . | tar -xf - -C "$SRC"

  case "$sub" in
    gambatte)
      (cd "$SRC" && make -f Makefile.libretro platform=osx ARCH=arm64 -j"$JOBS") ;;
    genesis_plus_gx)
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/genesis_plus_gx/genesis-plus-gx-sms-gg-tile-cache.patch"
      (cd "$SRC" && make -f Makefile.libretro platform=osx ARCH=arm64 -j"$JOBS") ;;
    snes9x)
      (cd "$SRC" && make -C libretro platform=osx ARCH=arm64 -j"$JOBS") ;;
    mednafen_pce)
      sed -i '' -e 's/const char \* ZEXPORT zError(err)/const char * ZEXPORT zError(int err)/' \
                -e '/^const char \* ZEXPORT zError(int err)$/{n;/^    int err;$/d;}' \
        "$SRC/deps/zlib-1.2.11/zutil.c"
      sed -i '' 's/^#      ifndef fdopen$/#      if 0 \/* patched: collides with macOS SDK fdopen declaration *\//' \
        "$SRC/deps/zlib-1.2.11/zutil.h"
      (cd "$SRC" && make platform=osx ARCH=arm64 -j"$JOBS") ;;
    fbneo)
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/fbneo/fbneo-neomahjong-dip-offset.patch"
      (cd "$SRC" && make -C src/burner/libretro platform=osx ARCH=arm64 -j"$JOBS") ;;
    mame2003_plus)
      sed -i '' 's/^#      ifndef fdopen$/#      if 0 \/* patched: collides with macOS SDK fdopen declaration *\//' \
        "$SRC/src/lib/zlib/zutil.h"
      (cd "$SRC" && make platform=osx ARCH=arm64 -j"$JOBS") ;;
    mgba)
      cmake -S "$SRC" -B "$SRC/build-libretro" \
        -DBUILD_LIBRETRO=ON -DSKIP_LIBRARY=ON -DBUILD_QT=OFF -DBUILD_SDL=OFF \
        -DBUILD_TESTS=OFF -DBUILD_EXAMPLE=OFF -DBUILD_PYTHON=OFF -DBUILD_SUITE=OFF \
        -DBUILD_TOOLS=OFF -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 >/dev/null \
        && cmake --build "$SRC/build-libretro" -j"$JOBS" ;;
    pcsx_rearmed)
      (cd "$SRC" && make -f Makefile.libretro platform=osx ARCH=arm64 -j"$JOBS") ;;
    ppsspp)
      cmake -S "$SRC" -B "$SRC/build-libretro" \
        -DLIBRETRO=ON -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 >/dev/null \
        && cmake --build "$SRC/build-libretro" -j"$JOBS" ;;
    mednafen_wswan|mednafen_ngp|mednafen_pcfx|mednafen_saturn|stella2014)
      (cd "$SRC" && make -j"$JOBS" platform=osx ARCH=arm64) ;;
    mupen64plus_next)
      sed -i '' 's/defined(THINK_C) || defined(__SC__) || defined(TARGET_OS_MAC)/defined(THINK_C) || defined(__SC__)/' \
        "$SRC/custom/dependencies/libpng/pngpriv.h"
      sed -i '' -e 's/const char \* ZEXPORT zError(err)/const char * ZEXPORT zError(int err)/' \
                -e '/^const char \* ZEXPORT zError(int err)$/{n;/^    int err;$/d;}' \
        "$SRC/custom/dependencies/libzlib/zutil.c"
      sed -i '' 's/^#      ifndef fdopen$/#      if 0 \/* patched: collides with macOS SDK fdopen declaration *\//' \
        "$SRC/custom/dependencies/libzlib/zutil.h"
      python3 - "$SRC/GLideN64/src/Graphics/OpenGLContext/opengl_BufferedDrawer.cpp" <<'PATCHEOF'
import io, sys
p = sys.argv[1]
s = io.open(p, encoding="utf-8", newline="").read()
old = "\tm_cachedAttribArray->enableVertexAttribArray(rectAttrib::barycoords, true);\n"
if old in s and "if (_glinfo.coverage) {\n\t\tm_cachedAttribArray->enableVertexAttribArray(rectAttrib::barycoords, true);" not in s:
    s = s.replace(old, "", 1)
    old2 = "\tif (_glinfo.coverage)\n"
    i = s.find(old2)
    if i >= 0:
        j = s.find("\n", i + len(old2))
        line = s[i + len(old2):j]
        s = s[:i] + "\tif (_glinfo.coverage) {\n\t\tm_cachedAttribArray->enableVertexAttribArray(rectAttrib::barycoords, true);\n" + line + "\n\t}\n" + s[j + 1:]
    io.open(p, "w", encoding="utf-8", newline="").write(s)
PATCHEOF
      (cd "$SRC" && make -j"$JOBS" platform=osx ARCH=arm64) ;;
    parallel_dc)
      (cd "$SRC" && make -j"$JOBS" platform=osx arch=arm) ;;
    picodrive)
      (cd "$SRC" && make -f Makefile.libretro -j"$JOBS" platform=osx ARCHFLAGS="-arch arm64") ;;
    dolphin)
      cmake -S "$SRC" -B "$SRC/build-libretro" \
        -DLIBRETRO=ON -DENABLE_QT=OFF -DENABLE_NOGUI=OFF -DENABLE_TESTS=OFF \
        -DENABLE_AUTOUPDATE=OFF -DENABLE_ANALYTICS=OFF -DENABLE_LLVM=OFF \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 >/dev/null \
        && cmake --build "$SRC/build-libretro" -j"$JOBS" ;;
    pcsx2)
      cmake -S "$SRC" -B "$SRC/build-libretro" \
        -DLIBRETRO=ON -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 \
        -DCMAKE_DISABLE_FIND_PACKAGE_Qt5=TRUE >/dev/null \
        && cmake --build "$SRC/build-libretro" -j"$JOBS" ;;
    ruffle)
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/ruffle/ruffle-libretro-wgpu-core-vulkan.patch"
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/ruffle/ruffle-libretro-navigator.patch"
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/ruffle/ruffle-libretro-audio.patch"
      (cd "$SRC" && env -u RUSTFLAGS cargo build --release)
      python3 "$SCRIPT_DIR/fix-macho-string-align.py" "$SRC/target/release/libruffle_libretro.dylib"
      codesign -f -s - "$SRC/target/release/libruffle_libretro.dylib"
      mkdir -p "$SRC/dist"
      cp "$SRC/target/release/libruffle_libretro.dylib" "$SRC/dist/ruffle_libretro.dylib" ;;
    freej2me)
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/freej2me/freej2me-macos.patch"
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/freej2me/freej2me-jdk9-compat.patch"
      patch -d "$SRC" -p1 --forward --batch < "$ROOT/patches/freej2me/freej2me-hide-dock.patch"
      (cd "$SRC/src/libretro" && make platform=osx ARCH=arm64 -j"$JOBS")
      (cd "$SRC" && ant) ;;
  esac || { echo "=== [$sub] FAILED: build error" >&2; FAILED+=("$sub(build)"); continue; }

  found="$(find "$SRC" -name "$dylib" -not -path "*/.git/*" 2>/dev/null | head -1)"
  if [ -n "$found" ]; then
    cp "$found" "$OUT/$dylib"
    codesign -f -s - "$OUT/$dylib" >/dev/null 2>&1 || true
    echo "=== [$sub] OK -> $OUT/$dylib"
  else
    echo "=== [$sub] FAILED: built but $dylib not found" >&2
    FAILED+=("$sub(locate)")
  fi
done

if [ ${#FAILED[@]} -gt 0 ]; then
  echo "FAILURES: ${FAILED[*]}" >&2
  exit 1
fi
echo "ALL CORES BUILT"
