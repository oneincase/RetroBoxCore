"""Verify RetroBoxCore bundle provenance across desktop and Android targets."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from core_inputs import LOCK, MANIFESTS, ROOT, SCRIPTS, TOOLS, load_lock, require, sha

PATCHES = ROOT / "patches"
DIST = Path(os.environ.get("RETROBOX_CORE_DIST", ROOT / "dist"))
TARGETS = {
    "macos": ("macos", "dylib"),
    "windows": ("windows-x86_64", "dll"),
    "linux": ("linux-x86_64", "so"),
}


def expected(platform):
    if platform == "android":
        manifest = json.loads((MANIFESTS / "cores.json").read_text(encoding="utf-8"))["submodules"]
        return {f"lib{info['core_stem']}.so" for info in manifest.values()
                if "android" in info["targets"]}
    ext = TARGETS[platform][1]
    names = {name for name in load_lock() if name.endswith("." + ext)}
    names.update(f"{name}_libretro.{ext}" for name in
                 ("fbneo", "fceumm", "freej2me", "genesis_plus_gx", "ruffle", "vita3k", "cemu"))
    if len(names) != 26:
        raise ValueError("expected 26 distinct cores")
    return names


def inventory(platform, directory):
    found = {p.name: sha(p) for p in directory.glob("*_libretro.*")
             if p.is_file() and not p.is_symlink() and p.stat().st_size}
    if set(found) != expected(platform):
        raise ValueError(f"incomplete core inventory in {directory}: {set(found) ^ expected(platform)}")
    return found


def platform_dir(platform):
    if platform == "android":
        return DIST / "android/jniLibs/arm64-v8a"
    return DIST / TARGETS[platform][0]


def build_record(platform, directory):
    if platform == "android":
        licenses = DIST / "android/assets/licenses"
    else:
        licenses = directory / "licenses"
    files = {p.relative_to(licenses).as_posix(): sha(p) for p in licenses.rglob("*")
             if p.is_file() and p.name != "core-build-v1.json"}
    if platform == "android":
        required = {"fceumm/build.txt", "RetroBox-LICENSE", "THIRD_PARTY.md", "build-cores-android.sh"}
        required.update(name[3:-len("_libretro.so")] + "/source.tgz" for name in expected("android"))
        if len(expected("android")) != 26 or not required <= files.keys():
            raise ValueError("missing Android source or license metadata")
    elif not {"fceumm/source.tgz", "fceumm/build.txt", "CORES-PROVENANCE.txt"} <= files.keys():
        raise ValueError("missing source or license metadata")

    scripts = sorted(PATCHES.rglob("*.patch")) + sorted(SCRIPTS.glob("build-cores*")) + [
        SCRIPTS / "build-fceumm.sh",
        SCRIPTS / "build-citra-vulkan.sh",
        SCRIPTS / "core_inputs.py",
        SCRIPTS / "android_sources.py",
        SCRIPTS / "stage-vita-ffmpeg.py",
        MANIFESTS / "cores.json",
    ]
    manifest = json.loads((MANIFESTS / "cores.json").read_text(encoding="utf-8"))["submodules"]
    revisions = {
        "FBNEO": manifest["fbneo"]["rev"],
        "GENESIS_PLUS_GX": manifest["genesis_plus_gx"]["rev"],
        "RUFFLE": manifest["ruffle"]["rev"],
        "FREEJ2ME": manifest["freej2me"]["rev"],
        "VITA3K": manifest["vita3k"]["rev"],
        "CEMU": manifest["cemu"]["android_rev"] if platform == "android" else manifest["cemu"]["rev"],
        "PPSSPP": manifest["ppsspp"]["rev"],
        "FCEUMM": manifest["fceumm"]["rev"],
    }
    if platform == "windows":
        revisions.pop("FBNEO")
    if platform != "android":
        source_script = SCRIPTS / ("build-cores-windows.ps1" if platform == "windows"
                                   else f"build-cores-{platform}.sh")
        src_text = source_script.read_text(encoding="utf-8")
        for key, rev in revisions.items():
            if key == "FCEUMM":
                continue
            if rev not in src_text or os.environ.get(key + "_REV", rev) != rev:
                raise ValueError(f"review {platform} source revision for {key}")
    fceumm = (SCRIPTS / "build-fceumm.sh").read_text(encoding="utf-8")
    require(licenses / "fceumm/source.tgz", re.search(r"^sha=(\w+)", fceumm, re.M)[1])
    inputs = {} if platform == "android" else {n: rec for n, rec in load_lock().items() if n in expected(platform)}
    if platform == "macos" and os.environ.get("BUILD_CITRA_VULKAN") == "1":
        revisions["CITRA"] = manifest["citra"]["rev"]
        inputs.pop("citra_libretro.dylib", None)
    commit = os.environ.get("GITHUB_SHA") or subprocess.check_output(
        ["git", "-C", str(ROOT), "rev-parse", "HEAD"], text=True).strip()
    return dict(
        commit=commit,
        platform=platform,
        lock=sha(LOCK),
        manifest=sha(MANIFESTS / "cores.json"),
        buildbot=inputs,
        revisions=revisions,
        cores=inventory(platform, directory),
        licenses=files,
        scripts={p.relative_to(ROOT).as_posix(): sha(p) for p in scripts},
        tools={k: list(v) for k, v in TOOLS.items()} if platform == "linux" else {},
    )


def check_record(platform, directory, create=False):
    record = build_record(platform, directory)
    licenses = (DIST / "android/assets/licenses") if platform == "android" else (directory / "licenses")
    target = licenses / "core-build-v1.json"
    if create:
        target.write_text(json.dumps(record, sort_keys=True, indent=2) + "\n")
    elif json.loads(target.read_text(encoding="utf-8")) != record:
        raise ValueError("bundle differs from its source, commit, license or core inventory")
    return record


if __name__ == "__main__":
    action, argument = sys.argv[1:]
    if action == "record":
        check_record(argument, platform_dir(argument), os.environ.get("REBUILT", "true") == "true")
    elif action == "verify":
        check_record(argument, platform_dir(argument), create=False)
    else:
        raise ValueError(action)
