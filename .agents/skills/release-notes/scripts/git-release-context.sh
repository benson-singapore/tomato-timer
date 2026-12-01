#!/usr/bin/env bash
# Read-only: prints KEY=value release evidence from Git history. Never writes files.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  git-release-context.sh [--tag vX.Y.Z]
  git-release-context.sh --target-tag vX.Y.Z [--from-tag vA.B.C]

  --tag         Existing tag to describe (default: newest tag by version).
  --target-tag  Planned tag that does not exist yet; target is HEAD.
  --from-tag    Start of range for --target-tag (empty = initial release).
EOF
}

tag=""
target_tag=""
from_tag=""
from_tag_set=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tag) tag="${2:-}"; shift 2 ;;
    --target-tag) target_tag="${2:-}"; shift 2 ;;
    --from-tag) from_tag="${2:-}"; from_tag_set=true; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

git rev-parse --git-dir >/dev/null 2>&1 || { echo "Not a git repository" >&2; exit 1; }

if [[ -n "$target_tag" ]]; then
  if git rev-parse -q --verify "refs/tags/$target_tag" >/dev/null; then
    echo "Tag $target_tag already exists; use --tag $target_tag" >&2
    exit 1
  fi
  target_ref="HEAD"
  echo "TAG=$target_tag"
  echo "PLANNED=true"
  if [[ "$from_tag_set" == false ]]; then
    from_tag="$(git tag --sort=-v:refname | head -n 1)"
  fi
  previous="$from_tag"
else
  if [[ -z "$tag" ]]; then
    tag="$(git tag --sort=-v:refname | head -n 1)"
    [[ -n "$tag" ]] || { echo "No tags found; use --target-tag" >&2; exit 1; }
  fi
  git rev-parse -q --verify "refs/tags/$tag" >/dev/null || { echo "Tag not found: $tag" >&2; exit 1; }
  target_ref="$tag"
  echo "TAG=$tag"
  echo "PLANNED=false"
  previous="$(git tag --sort=-v:refname | awk -v t="$tag" 'found {print; exit} $0 == t {found=1}')"
fi

echo "TAG_COMMIT=$(git rev-parse --short "$target_ref^{commit}")"
echo "TAG_DATE=$(git log -1 --format=%aI "$target_ref")"
echo "TAG_SUBJECT=$(git log -1 --format=%s "$target_ref")"

if [[ -n "$previous" ]]; then
  range="$previous..$target_ref"
  echo "PREVIOUS_TAG=$previous"
  echo "INITIAL_RELEASE=false"
else
  range="$target_ref"
  echo "PREVIOUS_TAG="
  echo "INITIAL_RELEASE=true"
fi
echo "RANGE=$range"

echo "[COMMITS]"
git log --no-merges --format='%h %aI %s' "$range"
echo "[STAT]"
if [[ -n "$previous" ]]; then
  git diff --stat "$previous" "$target_ref"
else
  git diff --stat "$(git hash-object -t tree /dev/null)" "$target_ref"
fi
