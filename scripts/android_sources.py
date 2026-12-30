"""Remove host metadata and upstream test keys from locally assembled sources."""
import os
from pathlib import Path, PurePosixPath
import sys
import tarfile
import tempfile


def clean(path):
    with tempfile.TemporaryDirectory(dir=path.parent) as temp:
        dest = Path(temp) / "source.tgz"
        with tarfile.open(path, "r|gz") as source, tarfile.open(dest, "w|gz", compresslevel=5) as target:
            for entry in source:
                name = PurePosixPath(entry.name)
                if (name.name.startswith("._") or name.name == ".DS_Store"
                        or name.suffix.lower() in {".keystore", ".p12", ".pfx", ".jks"}
                        or ".git" in name.parts):
                    continue
                if name.is_absolute() or ".." in name.parts:
                    raise ValueError(f"Unsafe source path: {name}")
                entry.uname = entry.gname = ""
                entry.uid = entry.gid = 0
                entry.pax_headers = {}
                target.addfile(entry, source.extractfile(entry) if entry.isfile() else None)
        os.replace(dest, path)


if __name__ == "__main__":
    # Leave SHA-pinned upstream downloads (including FCEUmm) byte-identical.
    root = Path(sys.argv[1])
    for core in ("ppsspp", "pcsx_rearmed", "melonds", "fbneo", "picodrive", "flycast",
                 "dolphin", "citra", "cemu", "vita3k"):
        clean(root / core / "source.tgz")
