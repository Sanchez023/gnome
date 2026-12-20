#!/bin/sh
# Rebuild an Ubuntu source package (gnome-shell or mutter) with an approved
# quilt patch set and a policy-compliant version (ADR-0004).
#
# Usage: rebuild.sh <gnome-shell|mutter> <patch-set-dir> [--dry-run]
# Env:
#   MACOS_N=1                 downstream patch iteration number (>=1, no leading zeros)
#   SERIES_M=26.04.1          Ubuntu series build number (suffix ~ubuntu<SERIES_M>);
#                             defaults to ${CHANNEL_UBUNTU_RELEASE}.1 from baseline.env
#   BASE_OVERRIDE=<version>   override baseline version from baseline.env
#   DEBSRC=1                  (real run) requires deb-src entries; apt-get source is used
#   WORKDIR=<dir>             staging directory (must be fresh/empty; default: mktemp -d)
#
# Real runs:
#   1. apt-get source <pkg>=<base> (extracts; deb-src required)
#   2. copy patch-set-dir/*.patch into debian/patches/ and append to series
#   3. dpkg-source --before-build / dpkg-buildpackage -us -uc -b (dependency
#      check: dpkg-checkbuilddeps must pass; see README for build deps)
#   4. validate the produced version via publish-repo.sh --check-version
# Dry runs only print the plan and the computed version (no network/build).
set -eu

DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
# shellcheck disable=SC1091
. "$DIR/baseline.env"

usage() {
  echo "Usage: $0 <gnome-shell|mutter> <patch-set-dir> [--dry-run]" >&2
}

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
  usage
  exit 2
fi

pkg=$1
patchdir=$2
dry_run=0
if [ "$#" -eq 3 ] && [ -n "${3:-}" ]; then
  if [ "$3" = "--dry-run" ]; then
    dry_run=1
  else
    echo "refuse: unknown option or extra argument: '$3'" >&2
    usage
    exit 2
  fi
fi

[ -n "$pkg" ] || { usage; exit 2; }
[ -n "$patchdir" ] || { usage; exit 2; }

case "$pkg" in
  gnome-shell)
    base=${BASE_OVERRIDE:-$GNOME_SHELL_SOURCE_BASE}
    ;;
  mutter)
    base=${BASE_OVERRIDE:-$MUTTER_SOURCE_BASE}
    ;;
  *)
    echo "refuse: only gnome-shell or mutter are allowed" >&2
    exit 2
    ;;
esac

[ -d "$patchdir" ] || { echo "refuse: patch set dir not found: $patchdir" >&2; exit 2; }
# Normalize before any cd into WORKDIR / the source tree so relative patch-set
# paths still resolve when copying patches later.
patchdir=$(CDPATH= cd -- "$patchdir" && pwd) || {
  echo "refuse: cannot resolve patch set dir: $2" >&2
  exit 2
}

series_m=${SERIES_M:-}
if [ -z "$series_m" ] && [ -n "${CHANNEL_UBUNTU_RELEASE:-}" ]; then
  series_m="${CHANNEL_UBUNTU_RELEASE}.1"
fi
channel_series=${CHANNEL_SERIES:-}
[ -n "$channel_series" ] || { echo "refuse: CHANNEL_SERIES missing in baseline.env" >&2; exit 2; }
macos_n=${MACOS_N:-1}

version=$("$DIR/patch-version.sh" "$base" "$macos_n" "$series_m")
"$DIR/publish-repo.sh" --check-version "$version"

has_patch=0
for p in "$patchdir"/*.patch; do
  if [ -f "$p" ]; then
    has_patch=1
  fi
done
[ "$has_patch" -eq 1 ] || { echo "refuse: no *.patch files in $patchdir" >&2; exit 4; }

[ -f "$patchdir/META" ] || { echo "refuse: missing META in $patchdir (Feature/ADR/Upstream/Revisit)" >&2; exit 4; }
for key in FEATURE ADR UPSTREAM REVISIT_AFTER GNOME_NEXT_CHECK; do
  if ! grep -q "^${key}=[^[:space:]]" "$patchdir/META" 2>/dev/null; then
    echo "refuse: META missing or empty field '$key' in $patchdir/META" >&2
    exit 4
  fi
done

# If approved.list has any non-comment entries, this patch-set must be listed.
approved_file="$DIR/approved.list"
if [ -f "$approved_file" ] && grep -qv '^[[:space:]]*\(#\|$\)' "$approved_file" 2>/dev/null; then
  feature_id=$(basename "$patchdir")
  if ! grep -v '^[[:space:]]*\(#\|$\)' "$approved_file" \
      | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' \
      | grep -Fxq -e "$feature_id"; then
    echo "refuse: patch-set '$feature_id' is not registered in approved.list" >&2
    exit 4
  fi
fi

echo "PLAN: pkg=$pkg upstream-base=$base new-version=$version"
echo "PLAN: patches:"
for p in "$patchdir"/*.patch; do
  if [ -f "$p" ]; then
    echo "  $(basename "$p")"
  fi
done
echo "PLAN: steps:"
echo "  1. apt-get source $pkg=$base"
echo "  2. copy patches into debian/patches/ and append to debian/patches/series"
echo "  3. dch -D $channel_series -v $version 'Downstream patch build ($(basename "$patchdir"))'"
echo "  4. dpkg-checkbuilddeps && dpkg-buildpackage -us -uc -b"
echo "  5. $DIR/publish-repo.sh <deb-dir> [--dry-run]"

if [ "$dry_run" -eq 1 ]; then
  echo "DRY-RUN: no source fetched; no build performed"
  exit 0
fi

command -v apt-get >/dev/null 2>&1 || { echo "apt-get missing" >&2; exit 2; }
command -v dpkg-buildpackage >/dev/null 2>&1 || { echo "dpkg-buildpackage missing" >&2; exit 2; }
command -v dpkg-source >/dev/null 2>&1 || { echo "dpkg-source missing" >&2; exit 2; }
command -v dpkg-checkbuilddeps >/dev/null 2>&1 || { echo "dpkg-checkbuilddeps missing" >&2; exit 2; }
command -v dch >/dev/null 2>&1 || { echo "devscripts/dch missing" >&2; exit 2; }

if [ -n "${WORKDIR:-}" ]; then
  workdir=$WORKDIR
  mkdir -p "$workdir"
  if [ -n "$(ls -A "$workdir" 2>/dev/null)" ]; then
    echo "refuse: WORKDIR must be a fresh/empty directory: $workdir" >&2
    exit 5
  fi
else
  workdir=$(mktemp -d)
fi
workdir=$(CDPATH= cd -- "$workdir" && pwd)
cd "$workdir"

if ! apt-get source "$pkg=$base"; then
  echo "refuse: apt-get source failed for $pkg=$base (is deb-src enabled and is that exact baseline version available?)" >&2
  exit 5
fi

srcdir=""
srccount=0
for d in "$workdir"/"${pkg}"-*; do
  if [ -d "$d" ]; then
    srcdir=$d
    srccount=$((srccount + 1))
  fi
done
if [ "$srccount" -ne 1 ]; then
  echo "refuse: expected exactly one source directory ${pkg}-* in $workdir after apt-get source (found $srccount)" >&2
  exit 5
fi

cd "$srcdir"
if [ ! -f debian/changelog ]; then
  echo "refuse: missing debian/changelog in fetched source: $srcdir" >&2
  exit 5
fi
src_version=$(sed -n '1s/^[^(]*(\([^)]*\)).*/\1/p' debian/changelog)
if [ -z "$src_version" ]; then
  echo "refuse: cannot parse source version from $srcdir/debian/changelog" >&2
  exit 5
fi
if [ "$src_version" != "$base" ]; then
  echo "refuse: fetched source version '$src_version' does not match baseline '$base'" >&2
  exit 5
fi

mkdir -p debian/patches
# Validate the whole patch set against the existing tree before changing it.
for p in "$patchdir"/*.patch; do
  if [ ! -f "$p" ]; then
    continue
  fi
  name=$(basename "$p")
  case "$name" in
    *[[:space:]]*)
      echo "refuse: patch filename contains whitespace: '$name'" >&2
      exit 4
      ;;
  esac
  if [ -e "debian/patches/$name" ]; then
    echo "refuse: patch '$name' already exists in debian/patches (would overwrite)" >&2
    exit 4
  fi
  if [ -f debian/patches/series ] && grep -Fxq -e "$name" debian/patches/series; then
    echo "refuse: patch '$name' is already listed in debian/patches/series" >&2
    exit 4
  fi
done

if [ ! -f debian/patches/series ]; then
  : > debian/patches/series
fi
# Make sure appending starts on a fresh line.
if [ -s debian/patches/series ]; then
  if [ "$(tail -c 1 debian/patches/series | wc -l)" -eq 0 ]; then
    printf '\n' >> debian/patches/series
  fi
fi

for p in "$patchdir"/*.patch; do
  if [ ! -f "$p" ]; then
    continue
  fi
  name=$(basename "$p")
  cp "$p" "debian/patches/$name"
  printf '%s\n' "$name" >> debian/patches/series
done

dch -D "$channel_series" -v "$version" "Downstream patch build ($(basename "$patchdir"))"
dpkg-source --before-build .
dpkg-checkbuilddeps
dpkg-buildpackage -us -uc -b

"$DIR/publish-repo.sh" --check-version "$version"
echo "BUILD_OK: $workdir"
