#!/bin/bash
# Emit JSON of pending updates: omarchy, system (repo), AUR, with size stats.
set -uo pipefail

omarchy=""
if command -v omarchy-update-available >/dev/null 2>&1; then
  omarchy="$(omarchy-update-available 2>/dev/null || true)"
fi

repo=""
if command -v checkupdates >/dev/null 2>&1; then
  repo="$(checkupdates --nocolor 2>/dev/null || true)"
else
  repo="$(pacman -Qu 2>/dev/null || true)"
fi

aur=""
if command -v yay >/dev/null 2>&1 && pacman -Qem >/dev/null 2>&1; then
  aur="$(timeout 60 yay -Qua --color never 2>/dev/null || true)"
fi

apps="$(pacman -Q --color never 2>/dev/null || true)"

# Calculate size to download (repo packages only)
repo_size_mb="0"
if [ -n "$repo" ]; then
  if command -v pacman >/dev/null 2>&1; then
    repo_size_bytes="$(pacman -Sp --print-format '%s' $repo 2>/dev/null | awk '{sum+=$1} END {print sum}' || echo 0)"
    repo_size_mb="$(echo "scale=1; $repo_size_bytes / 1048576" | bc -l 2>/dev/null | cut -d. -f1 || echo 0)"
  fi
fi

OMARCHY="$omarchy" REPO="$repo" AUR="$aur" APPS="$apps" REPO_SIZE_MB="$repo_size_mb" python3 - <<'PY'
import json
import os


def parse_ver(text, drop_phrases=()):
    out = []
    for line in (text or "").splitlines():
        line = line.strip()
        if not line:
            continue
        if any(phrase in line.lower() for phrase in drop_phrases):
            continue
        parts = line.split(" -> ")
        if len(parts) == 2:
            left = parts[0].rsplit(" ", 1)
            out.append({
                "name": left[0],
                "old": left[1] if len(left) > 1 else "",
                "new": parts[1].strip(),
            })
        else:
            out.append({"name": line, "old": "", "new": ""})
    return out

def parse_apps(text):
    out = []
    for line in (text or "").splitlines():
        parts = line.split()
        if len(parts) >= 2:
            out.append({"name": parts[0], "version": parts[1]})
    return out

omarchy_list = parse_ver(os.environ.get("OMARCHY"), ("is up to date",))
repo_list = parse_ver(os.environ.get("REPO"))
aur_list = parse_ver(os.environ.get("AUR"))
apps_list = parse_apps(os.environ.get("APPS"))

try:
    repo_size_mb = int(os.environ.get("REPO_SIZE_MB", "0"))
except ValueError:
    repo_size_mb = 0

print(json.dumps({
    "omarchy": omarchy_list,
    "repo": repo_list,
    "aur": aur_list,
    "apps": apps_list,
    "repoSizeMB": repo_size_mb,
}))
PY
