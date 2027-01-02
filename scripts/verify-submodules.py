#!/usr/bin/env python3
"""Verify that manifests/cores.json, .gitmodules, patches/, and build scripts are consistent."""
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = json.loads((ROOT / "manifests/cores.json").read_text(encoding="utf-8"))["submodules"]


def parse_gitmodules(path: Path) -> dict[str, dict[str, str]]:
    entries: dict[str, dict[str, str]] = {}
    current = None
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        m = re.match(r'^\[submodule\s+"([^"]+)"\]$', line)
        if m:
            current = m.group(1)
            entries[current] = {}
        elif current and "=" in line:
            k, v = [p.strip() for p in line.split("=", 1)]
            entries[current][k] = v
    return entries


def main() -> int:
    errors = []
    gm = parse_gitmodules(ROOT / ".gitmodules")
    expected_paths = {info["path"]: (name, info) for name, info in MANIFEST.items()}
    if set(gm) != set(expected_paths):
        errors.append(f".gitmodules keys differ from manifest: {set(gm) ^ set(expected_paths)}")

    for path_key, (name, info) in expected_paths.items():
        g = gm.get(path_key, {})
        if g.get("path") != path_key or g.get("url") != info["repo"]:
            errors.append(f".gitmodules mismatch for {name}: {g} vs {info['repo']}")
        if "branch" in info and g.get("branch") != info["branch"]:
            errors.append(f".gitmodules branch mismatch for {name}: {g.get('branch')} vs {info['branch']}")

        for scope, patches in info.get("patches", {}).items():
            for p in patches:
                if not (ROOT / p).is_file():
                    errors.append(f"Missing patch for {name} ({scope}): {p}")

    # Check gitlinks in git index when git repo is initialized
    ls_stage = subprocess.run(["git", "-C", str(ROOT), "ls-files", "--stage", "cores/"],
                              capture_output=True, text=True)
    if ls_stage.returncode == 0 and ls_stage.stdout.strip():
        indexed = {}
        for line in ls_stage.stdout.splitlines():
            meta, rel = line.split("\t", 1)
            mode, sha, _stage = meta.split()
            indexed[rel] = (mode, sha)
        for path_key, (name, info) in expected_paths.items():
            got = indexed.get(path_key)
            if got != ("160000", info["rev"]):
                errors.append(f"Git index gitlink mismatch for {path_key}: {got} != ('160000', {info['rev']})")

    # Check revision pins in build scripts
    for script_name, check_fbneo in [
        ("build-cores-macos.sh", True),
        ("build-cores-linux.sh", True),
        ("build-cores-windows.ps1", False),
    ]:
        text = (ROOT / "scripts" / script_name).read_text(encoding="utf-8")
        for key, manifest_key in [
            ("GENESIS_PLUS_GX", "genesis_plus_gx"),
            ("RUFFLE", "ruffle"),
            ("FREEJ2ME", "freej2me"),
            ("VITA3K", "vita3k"),
            ("CEMU", "cemu"),
            ("PPSSPP", "ppsspp"),
        ] + ([("FBNEO", "fbneo")] if check_fbneo else []):
            rev = MANIFEST[manifest_key]["rev"]
            if rev not in text:
                errors.append(f"{script_name} missing pinned {key} rev {rev}")

    fceumm_text = (ROOT / "scripts/build-fceumm.sh").read_text(encoding="utf-8")
    if MANIFEST["fceumm"]["rev"] not in fceumm_text:
        errors.append("build-fceumm.sh missing pinned FCEUmm rev")

    citra_text = (ROOT / "scripts/build-citra-vulkan.sh").read_text(encoding="utf-8")
    if MANIFEST["citra"]["rev"] not in citra_text:
        errors.append("build-citra-vulkan.sh missing pinned Citra rev")

    if errors:
        for e in errors:
            print(f"ERROR: {e}", file=sys.stderr)
        return 1

    print(f"Verified {len(MANIFEST)} submodules, .gitmodules, patches, and script revisions.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
