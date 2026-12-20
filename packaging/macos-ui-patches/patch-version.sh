#!/bin/sh
# Compute a policy-compliant downstream patch version (ADR-0004):
#   no epoch; <upstream-base>+macos<N>~ubuntu<SERIES>.<M>
# Usage: patch-version.sh UPSTREAM_BASE MACOS_N SERIES_M
# Example: patch-version.sh 50.1-0ubuntu1.5 1 26.04.1
#          -> 50.1-0ubuntu1.5+macos1~ubuntu26.04.1
set -eu

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 UPSTREAM_BASE MACOS_N SERIES_M" >&2
  exit 2
fi

base=$1
n=$2
m=$3

case "$base" in
  ''|*:*)
    echo "refuse: upstream base must be non-empty and without epoch: '$base'" >&2
    exit 3
    ;;
  *+macos*)
    echo "refuse: upstream base already has a +macos suffix: '$base'" >&2
    exit 4
    ;;
  *[[:space:]]*)
    echo "refuse: upstream base must not contain whitespace: '$base'" >&2
    exit 4
    ;;
esac

# MACOS_N: positive integer, no leading zeros.
case "$n" in
  ''|*[!0-9]*)
    echo "refuse: MACOS_N must be digits: '$n'" >&2
    exit 5
    ;;
  0|0*)
    echo "refuse: MACOS_N must be >= 1 and must not have leading zeros: '$n'" >&2
    exit 5
    ;;
esac

# SERIES_M: 2-3 dot-separated non-empty numeric segments (e.g. 26.04 or 26.04.1).
validate_series_m() {
  _m=$1
  case "$_m" in
    ''|.*|*.|*..*|*[!0-9.]*)
      return 1
      ;;
  esac
  _rest=${_m#*.}
  # Require at least two segments.
  [ "$_rest" != "$_m" ] || return 1
  case "$_rest" in
    *.*)
      # Third segment: must be non-empty digits with no further dots.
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

if ! validate_series_m "$m"; then
  echo "refuse: SERIES_M must be 2-3 dot-separated non-empty numeric segments (e.g. 26.04.1): '$m'" >&2
  exit 5
fi

version="${base}+macos${n}~ubuntu${m}"

case "$version" in
  *:*)
    echo "refuse: epoch is forbidden in the patch channel: '$version'" >&2
    exit 3
    ;;
esac

printf '%s\n' "$version"
