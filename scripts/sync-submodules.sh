#!/usr/bin/env bash
set -euo pipefail

# Sync pinned RetroBoxCore Git submodules under cores/.
# Usage:
#   scripts/sync-submodules.sh [core_name...|all] [--recursive]

CORE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RECURSIVE=0
WANT=()

for arg in "$@"; do
  case "$arg" in
    --recursive) RECURSIVE=1 ;;
    -h|--help)
      echo "Usage: $0 [core_name...|all] [--recursive]"
      exit 0
      ;;
    *) WANT+=("$arg") ;;
  esac
done

if [[ ${#WANT[@]} -eq 0 ]]; then
  WANT=("all")
fi

retry_cmd() {
  local attempt=1
  local max_attempts=4
  while true; do
    if "$@"; then
      return 0
    fi
    if [[ "$attempt" -ge "$max_attempts" ]]; then
      echo "ERROR: command failed after $max_attempts attempts: $*" >&2
      return 1
    fi
    echo "WARN: retry ($attempt/$max_attempts) in $((attempt * 5))s: $*" >&2
    sleep $((attempt * 5))
    attempt=$((attempt + 1))
  done
}

mapfile_targets=()
while IFS= read -r line; do
  mapfile_targets+=("$line")
done < <(python3 - "$CORE_ROOT/manifests/cores.json" "${WANT[@]}" <<'PY'
import json, sys
manifest = json.loads(open(sys.argv[1], encoding="utf-8").read())["submodules"]
want = sys.argv[2:]
if want == ["all"]:
    selected = list(manifest.items())
else:
    selected = []
    for w in want:
        key = w.removeprefix("cores/")
        if key not in manifest:
            raise SystemExit(f"Unknown core submodule: {w}")
        selected.append((key, manifest[key]))
for key, info in selected:
    print(f"{key}|{info['path']}|{info['repo']}|{info['rev']}|{int(bool(info.get('submodules')))}")
PY
)

for entry in "${mapfile_targets[@]}"; do
  IFS='|' read -r name rel url rev has_sub <<<"$entry"
  echo "[sync-submodules] $name -> $rel @ ${rev:0:10}"
  git -C "$CORE_ROOT" submodule sync -- "$rel" >/dev/null 2>&1 || true
  if [[ ! -d "$CORE_ROOT/$rel/.git" && ! -f "$CORE_ROOT/$rel/.git" ]]; then
    retry_cmd git -C "$CORE_ROOT" submodule update --init --depth 1 -- "$rel" || {
      git_dir="$CORE_ROOT/.git/modules/$rel"
      rm -rf "$CORE_ROOT/$rel" "$git_dir"
      mkdir -p "$CORE_ROOT/$rel" "$(dirname "$git_dir")"
      git init --separate-git-dir="$git_dir" "$CORE_ROOT/$rel" >/dev/null
      git -C "$CORE_ROOT/$rel" remote add origin "$url"
      retry_cmd git -C "$CORE_ROOT/$rel" fetch --depth 1 origin "$rev" || retry_cmd git -C "$CORE_ROOT/$rel" fetch origin
      git -C "$CORE_ROOT/$rel" checkout -qf "$rev"
    }
  else
    cur="$(git -C "$CORE_ROOT/$rel" rev-parse HEAD 2>/dev/null || true)"
    if [[ "$cur" != "$rev" ]]; then
      retry_cmd git -C "$CORE_ROOT/$rel" fetch --depth 1 origin "$rev" || retry_cmd git -C "$CORE_ROOT/$rel" fetch origin
      git -C "$CORE_ROOT/$rel" checkout -qf "$rev"
    fi
  fi
  if [[ "$RECURSIVE" == "1" && "$has_sub" == "1" ]]; then
    git -C "$CORE_ROOT/$rel" submodule sync --recursive
    retry_cmd git -C "$CORE_ROOT/$rel" submodule update --init --recursive --depth=1 \
      || retry_cmd git -C "$CORE_ROOT/$rel" submodule update --init --recursive
  fi
done
