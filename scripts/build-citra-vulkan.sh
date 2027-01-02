#!/usr/bin/env bash
# Build patched Vulkan/MoltenVK Citra libretro core for macOS arm64 from the cores/citra submodule.
# Leaves cores/citra completely clean by staging into build/macos/citra-vulkan/.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SUBMODULE="$ROOT/cores/citra"
BUILD_SRC="$ROOT/build/macos/citra-vulkan"
OUT="${OUT_DIR:-$ROOT/dist/macos}"
CLEAN_CORE_BUILD_DIRS="${CLEAN_CORE_BUILD_DIRS:-0}"
REV="ffd1281b76c0bc1ef3f71c711eed8f2a2b8d1ad3"

mkdir -p "$OUT" "$(dirname "$BUILD_SRC")"
bash "$SCRIPT_DIR/sync-submodules.sh" citra --recursive

rm -rf "$BUILD_SRC"
mkdir -p "$BUILD_SRC"
tar -cf - -C "$SUBMODULE" --exclude=".git" --exclude="build-*" . | tar -xf - -C "$BUILD_SRC"
printf '%s\n' "$REV" > "$BUILD_SRC/GIT-COMMIT"
printf '%s\n' "${REV:0:9}" > "$BUILD_SRC/GIT-TAG"

cd "$BUILD_SRC"
patch_dir="$ROOT/patches/citra"
for name in macos-vulkan queue validation savestate devicelost d16rg8 swshaders reload3ds resscale hwasync syncpresent android-resize; do
  patch -p1 --forward --batch < "$patch_dir/citra-libretro-$name.patch"
done

if ! command -v glslang >/dev/null 2>&1 && ! command -v glslangValidator >/dev/null 2>&1; then
  echo "ERROR: glslang (or glslangValidator) not found; install via 'brew install glslang'." >&2
  exit 1
fi
MVK_PREFIX="$(brew --prefix molten-vk 2>/dev/null || echo /opt/homebrew/opt/molten-vk)"
cmake -G Ninja -S . -B build-macos \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DENABLE_LIBRETRO=ON -DENABLE_QT=OFF -DENABLE_SDL2=OFF -DENABLE_WEB_SERVICE=OFF \
  -DENABLE_SCRIPTING=OFF -DENABLE_OPENAL=OFF -DENABLE_LIBUSB=OFF -DENABLE_CUBEB=OFF \
  -DENABLE_TESTS=OFF -DENABLE_OPT=OFF -DUSE_SYSTEM_MOLTENVK=ON -DCMAKE_PREFIX_PATH="$MVK_PREFIX;/opt/homebrew"
ninja -C build-macos -j "$(sysctl -n hw.ncpu 2>/dev/null || echo 4)" citra_libretro

candidate="$(mktemp "$OUT/.citra_libretro.XXXXXX")"
trap 'rm -f "$candidate"' EXIT
cp -p build-macos/citra_libretro.dylib "$candidate"
for old_mvk in \
  "$MVK_PREFIX/lib/libMoltenVK.dylib" \
  "/opt/homebrew/opt/molten-vk/lib/libMoltenVK.dylib" \
  "/opt/homebrew/lib/libMoltenVK.dylib" \
  "/usr/local/opt/molten-vk/lib/libMoltenVK.dylib"
do
  install_name_tool -change "$old_mvk" @loader_path/libMoltenVK.dylib "$candidate" 2>/dev/null || true
done
strip -x "$candidate" >/dev/null 2>&1 || true
codesign -f -s - "$candidate"
mv -f "$candidate" "$OUT/citra_libretro.dylib"
if [[ "$CLEAN_CORE_BUILD_DIRS" == "1" ]]; then
  rm -rf "$BUILD_SRC"
fi
echo "=== citra OK -> $OUT/citra_libretro.dylib"
