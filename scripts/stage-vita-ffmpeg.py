"""Preserve the pinned FFmpeg submodule release tag when staging without .git."""
from pathlib import Path
import subprocess
import sys


def stage(dest):
    vita = Path(__file__).resolve().parents[1] / "cores/vita3k"
    rev = subprocess.check_output(
        ["git", "-C", str(vita), "rev-parse", "HEAD:external/ffmpeg"], text=True).strip()
    cmake = dest / "external/ffmpeg/CMakeLists.txt"
    content = cmake.read_text(encoding="utf-8")
    start = content.index("execute_process(\n\tCOMMAND git rev-parse --short HEAD")
    end = content.index("OUTPUT_STRIP_TRAILING_WHITESPACE)", start)
    end += len("OUTPUT_STRIP_TRAILING_WHITESPACE)")
    cmake.write_text(content[:start] + f'set(FFMPEG_GIT_SHA "{rev[:7]}")' + content[end:], encoding="utf-8")


if __name__ == "__main__":
    stage(Path(sys.argv[1]))
