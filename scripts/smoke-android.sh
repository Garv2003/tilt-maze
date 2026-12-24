#!/usr/bin/env bash
# Launch smoke test for a release APK: installs it on a connected phone or a
# headless emulator (booting the configured AVD when nothing is attached),
# starts the app, waits, and fails if the app crashed or is no longer
# running. The release script runs it before publishing, so a build that
# dies at launch never ships.
#
# Usage: scripts/smoke-android.sh <path/to/app.apk> [seconds-to-wait]

set -euo pipefail

APK="${1:?usage: smoke-android.sh <apk> [seconds]}"
WAIT="${2:-20}"
PKG="dev.garvlabs.tiltmaze"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
AVD="${SMOKE_AVD:-hz}"

die() { echo "smoke: $*" >&2; exit 1; }

[[ -f "$APK" ]] || die "no APK at $APK"
command -v adb >/dev/null || die "adb not found"

if ! adb get-state >/dev/null 2>&1; then
  [[ -x "$SDK/emulator/emulator" ]] || die "no device and no emulator; connect a phone or install the emulator"
  "$SDK/emulator/emulator" -list-avds | grep -qx "$AVD" ||
    die "no AVD named '$AVD' (set SMOKE_AVD, or create one: \$ANDROID_HOME/cmdline-tools/*/bin/avdmanager list avd)"
  echo "smoke: booting emulator $AVD"
  nice -n 10 "$SDK/emulator/emulator" -avd "$AVD" -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -memory 2048 >/tmp/tiltmaze-smoke-emu.log 2>&1 &
  emu_pid=$!
  trap 'kill "$emu_pid" 2>/dev/null || true' EXIT
  # Bounded, and checked against the emulator process itself: a dead
  # process otherwise leaves `adb wait-for-device` (and the boot_completed
  # poll below it) blocked forever, since no device will ever enumerate.
  boot_deadline=$((SECONDS + 120))
  until adb get-state >/dev/null 2>&1; do
    kill -0 "$emu_pid" 2>/dev/null || die "emulator exited before coming online; see /tmp/tiltmaze-smoke-emu.log"
    (( SECONDS < boot_deadline )) || die "emulator did not come online within 120s; see /tmp/tiltmaze-smoke-emu.log"
    sleep 2
  done
  until [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]]; do
    kill -0 "$emu_pid" 2>/dev/null || die "emulator exited while booting; see /tmp/tiltmaze-smoke-emu.log"
    (( SECONDS < boot_deadline )) || die "emulator did not finish booting within 120s; see /tmp/tiltmaze-smoke-emu.log"
    sleep 3
  done
fi

adb install -r "$APK" >/dev/null || die "install failed"
adb logcat -c
adb shell am force-stop "$PKG"
adb shell am start -W -n "$PKG/.MainActivity" >/dev/null || die "could not start $PKG"
sleep "$WAIT"

CRASH="$(adb logcat -d -b crash | grep -A12 "Process: $PKG" || true)"
if [[ -n "$CRASH" ]]; then
  echo "$CRASH" >&2
  die "app crashed at launch"
fi
[[ -n "$(adb shell pidof "$PKG" | tr -d '\r')" ]] || die "app is not running after ${WAIT}s"
echo "smoke: $PKG launched and stayed up for ${WAIT}s"
