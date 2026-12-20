#!/bin/sh
# Validate and publish L2 patch packages (ADR-0004).
#
# Usage:
#   publish-repo.sh --check-version VERSION   # validate one version, exit 0/3/4/5
#   publish-repo.sh DEB_DIR [--dry-run]       # validate dir & publish
#
# Env:
#   PUBLISH_MODE=ppa|reprepro   (required unless --check-version / --dry-run)
#   PPA_TARGET=ppa:user/name    (for PUBLISH_MODE=ppa, uses dput; needs *.changes)
#   REPREPO_CONF=<path>         (for PUBLISH_MODE=reprepro: basedir, basedir/conf,
#                                or path to basedir/conf/distributions)
#   REPREPO_DIST=resolute       (default: CHANNEL_SERIES from baseline.env)
#   SERIES_M=26.04.1            (default: ${CHANNEL_UBUNTU_RELEASE}.1 from baseline.env)
#   ALLOW_EMPTY=0               (must stay 0: empty channel refuses publish)
set -eu

DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
# shellcheck disable=SC1091
. "$DIR/baseline.env"
approved="$DIR/approved.list"

series_m=${SERIES_M:-}
if [ -z "$series_m" ] && [ -n "${CHANNEL_UBUNTU_RELEASE:-}" ]; then
  series_m="${CHANNEL_UBUNTU_RELEASE}.1"
fi

validate_series_m() {
  _m=$1
  case "$_m" in
    ''|.*|*.|*..*|*[!0-9.]*)
      return 1
      ;;
  esac
  _rest=${_m#*.}
  [ "$_rest" != "$_m" ] || return 1
  case "$_rest" in
    *.*)
      _rest2=${_rest#*.}
      case "$_rest2" in
        ''|*[!0-9]*) return 1 ;;
      esac
      ;;
    *)
      case "$_rest" in
        ''|*[!0-9]*) return 1 ;;
      esac
      ;;
  esac
  return 0
}

check_version() {
  _v=$1
  case "$_v" in
    '')
      echo "refuse: version is empty" >&2
      return 4
      ;;
    *:*)
      echo "refuse: epoch is forbidden: '$_v'" >&2
      return 3
      ;;
    *[[:space:]]*)
      echo "refuse: version must not contain whitespace: '$_v'" >&2
      return 4
      ;;
  esac
  if ! validate_series_m "$series_m"; then
    echo "refuse: SERIES_M must be 2-3 dot-separated non-empty numeric segments (e.g. 26.04.1): '$series_m'" >&2
    return 5
  fi
  _suffix="~ubuntu${series_m}"
  case "$_v" in
    *"$_suffix") ;;
    *)
      echo "refuse: version '$_v' does not match <base>+macos<N>${_suffix}" >&2
      return 4
      ;;
  esac
  _body=${_v%"$_suffix"}
  case "$_body" in
    *+macos*) ;;
    *)
      echo "refuse: version '$_v' does not match <base>+macos<N>${_suffix}" >&2
      return 4
      ;;
  esac
  _base=${_body%+macos*}
  _n=${_body##*+macos}
  case "$_base" in
    '')
      echo "refuse: empty upstream base in version '$_v'" >&2
      return 4
      ;;
    *:*)
      echo "refuse: epoch is forbidden in version '$_v'" >&2
      return 3
      ;;
    *+macos*)
      echo "refuse: upstream base already contains +macos: '$_v'" >&2
      return 4
      ;;
  esac
  case "$_n" in
    ''|*[!0-9]*|0|0*)
      echo "refuse: MACOS_N must be a positive integer without leading zeros: '$_n' (version '$_v')" >&2
      return 5
      ;;
  esac
  return 0
}

if [ "${1:-}" = "--check-version" ]; then
  [ "$#" -eq 2 ] || { echo "Usage: $0 --check-version VERSION" >&2; exit 2; }
  check_version "$2"
  exit 0
fi

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "Usage: $0 DEB_DIR [--dry-run] | $0 --check-version VERSION" >&2
  exit 2
fi

deb_dir=$1
dry_run=0
if [ "$#" -eq 2 ]; then
  case "$2" in
    --dry-run) dry_run=1 ;;
    *)
      echo "refuse: unknown option '$2' (only --dry-run is accepted)" >&2
      exit 2
      ;;
  esac
fi

if [ -z "$deb_dir" ] || [ ! -d "$deb_dir" ]; then
  echo "Usage: $0 DEB_DIR [--dry-run] | $0 --check-version VERSION" >&2
  exit 2
fi

# Empty channel must never publish anything.
if ! grep -qv '^[[:space:]]*\(#\|$\)' "$approved" 2>/dev/null; then
  echo "refuse: channel is empty (no approved patches in approved.list)" >&2
  exit 11
fi

debs=$(find "$deb_dir" -maxdepth 1 -name '*.deb' -type f 2>/dev/null | sort)
if [ -z "$debs" ]; then
  echo "refuse: no .deb files in $deb_dir" >&2
  exit 12
fi

for deb in $debs; do
  version=$(dpkg-deb -f "$deb" Version 2>/dev/null) || {
    echo "refuse: cannot read Version from $deb" >&2
    exit 13
  }
  pkg=$(dpkg-deb -f "$deb" Package 2>/dev/null) || {
    echo "refuse: cannot read Package from $deb" >&2
    exit 13
  }
  src=$(dpkg-deb -f "$deb" Source 2>/dev/null || true)
  src=$(printf '%s\n' "$src" | sed 's/[[:space:]].*$//')
  if [ -z "$src" ]; then
    # No Source field: package name is the source name.
    src=$pkg
  fi
  check_version "$version"
  case "$src" in
    gnome-shell|mutter) ;;
    *)
      echo "refuse: unexpected package '$pkg' (source '$src'; only gnome-shell/mutter and their companion binaries are allowed)" >&2
      exit 13
      ;;
  esac
  echo "OK: $pkg $version"
done

if [ "$dry_run" -eq 1 ]; then
  echo "DRY-RUN: validation passed; not publishing"
  exit 0
fi

mode=${PUBLISH_MODE:-}
case "$mode" in
  ppa)
    [ -n "${PPA_TARGET:-}" ] || { echo "PUBLISH_MODE=ppa needs PPA_TARGET" >&2; exit 2; }
    changes_found=0
    for f in "$deb_dir"/*.changes; do
      if [ -f "$f" ]; then
        changes_found=1
      fi
    done
    if [ "$changes_found" -ne 1 ]; then
      echo "refuse: no .changes files in $deb_dir (dput requires .changes)" >&2
      exit 14
    fi
    command -v dput >/dev/null 2>&1 || { echo "refuse: dput not found" >&2; exit 2; }
    for f in "$deb_dir"/*.changes; do
      [ -f "$f" ] || continue
      dput "$PPA_TARGET" "$f"
    done
    ;;
  reprepro)
    [ -n "${REPREPO_CONF:-}" ] || { echo "PUBLISH_MODE=reprepro needs REPREPO_CONF" >&2; exit 2; }
    if [ -d "$REPREPO_CONF" ]; then
      if [ -d "$REPREPO_CONF/conf" ]; then
        reprepro_basedir=$REPREPO_CONF
      elif [ "$(basename -- "$REPREPO_CONF")" = "conf" ]; then
        reprepro_basedir=$(dirname -- "$REPREPO_CONF")
      else
        reprepro_basedir=$REPREPO_CONF
      fi
    elif [ -f "$REPREPO_CONF" ]; then
      repr_conf_parent=$(dirname -- "$REPREPO_CONF")
      if [ "$(basename -- "$repr_conf_parent")" = "conf" ]; then
        reprepro_basedir=$(dirname -- "$repr_conf_parent")
      else
        reprepro_basedir=$repr_conf_parent
      fi
    else
      echo "refuse: REPREPO_CONF not found: $REPREPO_CONF" >&2
      exit 2
    fi
    if [ ! -f "$reprepro_basedir/conf/distributions" ]; then
      echo "refuse: REPREPO_CONF does not point to a reprepro basedir/conf (missing $reprepro_basedir/conf/distributions): $REPREPO_CONF" >&2
      exit 2
    fi
    dist=${REPREPO_DIST:-${CHANNEL_SERIES:-}}
    [ -n "$dist" ] || { echo "refuse: REPREPO_DIST/CHANNEL_SERIES not set" >&2; exit 2; }
    command -v reprepro >/dev/null 2>&1 || { echo "refuse: reprepro not found" >&2; exit 2; }
    for deb in $debs; do
      reprepro -b "$reprepro_basedir" -C main includedeb "$dist" "$deb"
    done
    ;;
  *)
    echo "refuse: set PUBLISH_MODE=ppa or reprepro" >&2
    exit 2
    ;;
esac
