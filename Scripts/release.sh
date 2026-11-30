#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

current=$(tr -d '[:space:]' < VERSION)
IFS=. read -r major minor patch <<< "$current"

case "${1:-patch}" in
  major) next="$((major + 1)).0.0" ;;
  minor) next="$major.$((minor + 1)).0" ;;
  patch) next="$major.$minor.$((patch + 1))" ;;
  <->.<->.<->) next="$1" ;;
  *) echo "Usage: ./Scripts/release.sh [patch|minor|major|X.Y.Z]"; exit 1 ;;
esac

[[ "$(git branch --show-current)" == main ]] || { echo "Release from main."; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Commit or stash your changes first."; exit 1; }
git rev-parse -q --verify "refs/tags/v$next" >/dev/null && { echo "v$next already exists."; exit 1; }

echo "Releasing Glimpse $current → $next"
echo "$next" > VERSION
git commit -qam "Release v$next"
git tag -a "v$next" -m "Glimpse $next"
git push -q origin main "v$next"

echo "✓ Tagged v$next. GitHub Actions is building the DMG:"
echo "  https://github.com/alexdissi/Glimpse/actions/workflows/release.yml"
