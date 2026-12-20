#!/bin/sh
# Tests for the L2 patch channel version policy and scripts (FEAT-2026-12-18-011 / ADR-0004).
# Requires dpkg (available on Ubuntu 26.04 target). No root required.
set -eu

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../.." && pwd)
CH="$ROOT/packaging/macos-ui-patches"

fail=0
pass() { echo "PASS: $*"; }
flunk() { echo "FAIL: $*" >&2; fail=1; }

echo "== version computation & no-epoch policy =="
v=$("$CH/patch-version.sh" 50.1-0ubuntu1.5 1 26.04.1)
[ "$v" = "50.1-0ubuntu1.5+macos1~ubuntu26.04.1" ] && pass "patch-version computes $v" || flunk "patch-version got '$v'"
case "$v" in *:*) flunk "computed version contains epoch";; *) pass "no epoch in computed version";; esac

if "$CH/patch-version.sh" 1:50.1-0ubuntu1.5 1 26.04.1 >/dev/null 2>&1; then
  flunk "patch-version accepted epoch base"
else
  pass "patch-version rejects epoch base"
fi

echo "== Debian version ordering (no epoch; SRU always wins) =="
base=50.1-0ubuntu1.5
patched=50.1-0ubuntu1.5+macos1~ubuntu26.04.1
next_sru=50.1-0ubuntu1.6
dpkg --compare-versions "$patched" gt "$base" && pass "patched > base ($patched > $base)" || flunk "patched not > base"
dpkg --compare-versions "$next_sru" gt "$patched" && pass "next SRU > patched ($next_sru > $patched) — security upload wins" || flunk "next SRU does not beat patched"
dpkg --compare-versions "50.1-0ubuntu2" gt "$patched" && pass "later SRU (50.1-0ubuntu2) > patched" || flunk "later SRU does not beat patched"

echo "== publish-repo version validation =="
"$CH/publish-repo.sh" --check-version "$patched" >/dev/null && pass "publish-repo accepts policy version" || flunk "publish-repo rejected policy version"
if "$CH/publish-repo.sh" --check-version "1:$patched" >/dev/null 2>&1; then
  flunk "publish-repo accepted epoch version"
else
  pass "publish-repo rejects epoch version"
fi
if "$CH/publish-repo.sh" --check-version "50.1-0ubuntu1.5+macos1" >/dev/null 2>&1; then
  flunk "publish-repo accepted version without ~ubuntu26.04.1 series suffix"
else
  pass "publish-repo rejects non-series version"
fi

echo "== empty channel refuses to publish =="
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
if "$CH/publish-repo.sh" "$tmp" --dry-run >/dev/null 2>&1; then
  flunk "empty channel published"
else
  rc=$?; [ "$rc" -eq 11 ] && pass "empty channel refused (exit 11)" || flunk "empty channel wrong exit $rc"
fi

echo "== check-sru detection (dry-run overrides) =="
if ALERT_FILE="$tmp/alert.log" OVERRIDE_GNOME_SHELL="$base" OVERRIDE_MUTTER="$base" "$CH/check-sru.sh" --dry-run >/dev/null 2>&1; then
  pass "check-sru: no rebuild needed when archive == base"
else
  flunk "check-sru false-positive rebuild"
fi
set +e
out=$(ALERT_FILE="$tmp/alert.log" OVERRIDE_GNOME_SHELL=50.1-0ubuntu1.6 OVERRIDE_MUTTER="$base" "$CH/check-sru.sh" --dry-run 2>&1)
rc=$?
set -e
[ "$rc" -eq 10 ] && echo "$out" | grep -q "REBUILD_NEEDED gnome-shell base=50.1-0ubuntu1.5 archive=50.1-0ubuntu1.6" \
  && pass "check-sru: detects newer SRU with REBUILD_NEEDED and exit 10" || flunk "check-sru new SRU detection failed (rc=$rc out=$out)"
[ ! -e "$tmp/alert.log" ] && pass "check-sru --dry-run does not write alert file" || flunk "dry-run wrote alert file"

echo "== rebuild dry-run (no network/build) =="
mkdir -p "$tmp/patchset"
printf 'diff --git a/x b/x\n' > "$tmp/patchset/0001-demo.patch"
printf 'FEATURE=FEAT-DEMO\nADR=ADR-DEMO\nUPSTREAM=none\nREVISIT_AFTER=2027-06-18\nGNOME_NEXT_CHECK=51\n' > "$tmp/patchset/META"
out=$("$CH/rebuild.sh" gnome-shell "$tmp/patchset" --dry-run 2>&1)
echo "$out" | grep -q "PLAN: pkg=gnome-shell upstream-base=50.1-0ubuntu1.5 new-version=50.1-0ubuntu1.5+macos1~ubuntu26.04.1" \
  && pass "rebuild --dry-run computes policy version and plan" || flunk "rebuild dry-run output wrong: $out"
echo "$out" | grep -q "DRY-RUN: no source fetched; no build performed" && pass "rebuild --dry-run does not fetch/build" || flunk "rebuild dry-run did not stop"

echo
if [ "$fail" -eq 0 ]; then echo "PATCH CHANNEL TESTS: ALL PASS"; else echo "PATCH CHANNEL TESTS: FAILURES"; exit 1; fi
