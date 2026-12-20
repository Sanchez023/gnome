#!/bin/sh
# Detect Ubuntu archive updates newer than the baseline this channel was built
# against (ADR-0004). If a newer candidate exists, the channel's patch build has
# already yielded to Ubuntu (apt prefers the archive version) and must be
# rebuilt against the new base: print REBUILD_NEEDED lines, write an alert
# (unless --dry-run), and exit 10.
#
# Corner case: apt may report the channel's own version as Candidate
# (e.g. 50.1-0ubuntu1.5+macos1~ubuntu26.04.1). The +macos suffix is stripped
# before comparing with the baseline so the channel does not report itself as
# a newer archive upload.
#
# Usage: check-sru.sh [--dry-run]
# Env overrides (for tests/dry runs):
#   OVERRIDE_GNOME_SHELL=<version>   use this instead of apt-cache for gnome-shell
#   OVERRIDE_MUTTER=<version>        use this instead of apt-cache for mutter
#   ALERT_FILE=<path>                alert log path (default: alerts/rebuild-needed.log)
set -eu

DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
# shellcheck disable=SC1091
. "$DIR/baseline.env"

dry_run=0
case "$#" in
  0) ;;
  1)
    case "$1" in
      --dry-run) dry_run=1 ;;
      *)
        echo "Usage: $0 [--dry-run]" >&2
        exit 2
        ;;
    esac
    ;;
  *)
    echo "Usage: $0 [--dry-run]" >&2
    exit 2
    ;;
esac

alert_file=${ALERT_FILE:-$DIR/alerts/rebuild-needed.log}
needs_rebuild=0
report=""

candidate_version() {
  _cv_pkg=$1
  _cv_out=$(LC_ALL=C apt-cache policy "$_cv_pkg" 2>/dev/null) || _cv_out=""
  printf '%s\n' "$_cv_out" | LC_ALL=C awk '/Candidate:/ {print $2; exit}'
}

check_pkg() {
  _pkg=$1
  _base=$2
  _override=${3:-}

  if [ -z "$_base" ] || ! command -v dpkg >/dev/null 2>&1; then
    echo "SKIP: $_pkg (no baseline or dpkg unavailable)"
    return 0
  fi
  if [ -n "$_override" ]; then
    _candidate=$_override
  else
    if ! command -v apt-cache >/dev/null 2>&1; then
      echo "SKIP: $_pkg (apt-cache unavailable; cannot query archive)"
      return 0
    fi
    _candidate=$(candidate_version "$_pkg")
  fi
  if [ -z "$_candidate" ] || [ "$_candidate" = "(none)" ]; then
    echo "SKIP: $_pkg (no candidate version found; check apt sources and apt update)"
    return 0
  fi

  _compare=$_candidate
  case "$_candidate" in
    *+macos*)
      _compare=${_candidate%%+macos*}
      if [ -z "$_compare" ]; then
        echo "SKIP: $_pkg (malformed channel candidate '$_candidate')"
        return 0
      fi
      ;;
  esac

  if dpkg --compare-versions "$_compare" gt "$_base"; then
    _line="REBUILD_NEEDED $_pkg base=$_base archive=$_compare"
    if [ "$_compare" != "$_candidate" ]; then
      _line="$_line channel=$_candidate"
    fi
    echo "$_line"
    report="${report}${_line}
"
    needs_rebuild=1
  elif dpkg --compare-versions "$_compare" eq "$_compare" 2>/dev/null; then
    if [ "$_compare" != "$_candidate" ]; then
      echo "OK: $_pkg archive=$_candidate (upstream=$_compare) base=$_base"
    else
      echo "OK: $_pkg archive=$_candidate base=$_base"
    fi
  else
    echo "SKIP: $_pkg (unparseable or invalid candidate version '$_candidate')"
  fi
}

check_pkg gnome-shell "$GNOME_SHELL_SOURCE_BASE" "${OVERRIDE_GNOME_SHELL:-}"
check_pkg mutter "$MUTTER_SOURCE_BASE" "${OVERRIDE_MUTTER:-}"

if [ "$needs_rebuild" -eq 1 ]; then
  if [ "$dry_run" -eq 0 ]; then
    mkdir -p "$(dirname "$alert_file")"
    {
      printf '[%s] patch build yielded to Ubuntu archive update:\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      printf '%s' "$report"
    } >> "$alert_file"
  fi
  exit 10
fi
exit 0
