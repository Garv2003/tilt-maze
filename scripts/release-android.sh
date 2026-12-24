#!/usr/bin/env bash
# Builds a signed release APK of the Tilt Maze app without EAS, and optionally
# publishes it to the shared public Garv2003/releases repo as tiltmaze-v<version> and
# tiltmaze-latest releases.
#
# Usage (from anywhere; package scripts wrap it):
#   scripts/release-android.sh                    build into dist
#   scripts/release-android.sh --bump             raise the version first, then build
#   scripts/release-android.sh --publish          build, then upload to the shared releases repo
#   scripts/release-android.sh --bump --publish   the usual way to ship a new build
#
# Every build is launch-tested on a phone or emulator (scripts/smoke-android.sh)
# and --publish refuses to upload one that crashes. SKIP_SMOKE=1 skips the test
# for a local build only; it never skips it when publishing.
#
# --publish adds changelog/<version>.md, when it exists, to the release
# notes as "What's new". Write it before publishing.
#
# --bump raises the patch number of expo.version (0.1.0 -> 0.1.1) and
# expo.android.versionCode by one, in app.json and package.json. Commit
# those changes with the release.
#
# Settings come from release.env (committed, no secrets):
#   APP=tiltmaze                                 file and key name
#   DISPLAY_NAME=Tilt Maze                        release title (defaults to APP)
#   REPO=Garv2003/releases                       shared public repo for downloads
#   EXPO_PUBLIC_*=...                            optional, baked into the build
#
# The signing key lives outside the repo, in ~/.android-keys/$APP.jks, with
# its settings in ~/.android-keys/$APP.properties (store, alias, password).
# Back both up: losing them means users must uninstall to get updates.
#
# Needs a JDK 17 (JAVA_HOME_17 or ~/.local/jdk/jdk-17.0.21+9), the Android SDK
# (ANDROID_HOME or ~/Library/Android/sdk) with build-tools, and gh for
# --publish. The build runs at low priority on two workers so the Mac stays
# usable.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

PUBLISH=0
BUMP=0
for arg in "$@"; do
  case "$arg" in
    --publish) PUBLISH=1 ;;
    --bump) BUMP=1 ;;
    *) echo "release-android: unknown option $arg" >&2; exit 2 ;;
  esac
done

cd "$SCRIPT_DIR/.."

export JAVA_HOME="${JAVA_HOME_17:-$HOME/.local/jdk/jdk-17.0.21+9/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$PATH"

die() { echo "release-android: $*" >&2; exit 1; }

[[ -f app.json ]] || die "no app.json in $(pwd)"
[[ -f release.env ]] || die "missing release.env (APP, REPO)"
set -a; source ./release.env; set +a
[[ -n "${APP:-}" && -n "${REPO:-}" ]] || die "release.env needs APP and REPO"
[[ -x "$JAVA_HOME/bin/java" ]] || die "no JDK 17 at $JAVA_HOME (set JAVA_HOME_17)"
[[ -d "$ANDROID_HOME/build-tools" ]] || die "no Android SDK build-tools under $ANDROID_HOME"

PROPS="$HOME/.android-keys/$APP.properties"
[[ -f "$PROPS" ]] || die "no signing key settings: $PROPS"
KEYSTORE=$(sed -n 's/^store=//p' "$PROPS")
ALIAS=$(sed -n 's/^alias=//p' "$PROPS")
export TILTMAZE_KEY_PASS
TILTMAZE_KEY_PASS=$(sed -n 's/^password=//p' "$PROPS")
[[ -f "$KEYSTORE" ]] || die "keystore not found: $KEYSTORE"

if (( BUMP )); then
  node -e '
    const fs = require("fs")
    const app = JSON.parse(fs.readFileSync("app.json", "utf8"))
    const pkg = JSON.parse(fs.readFileSync("package.json", "utf8"))
    const [major, minor, patch] = app.expo.version.split(".").map(Number)
    const next = `${major}.${minor}.${patch + 1}`
    app.expo.version = next
    app.expo.android.versionCode = (app.expo.android.versionCode ?? 0) + 1
    pkg.version = next
    fs.writeFileSync("app.json", JSON.stringify(app, null, 2) + "\n")
    fs.writeFileSync("package.json", JSON.stringify(pkg, null, 2) + "\n")
    console.log(`Bumped to ${next} (${app.expo.android.versionCode})`)
  '
fi

VERSION=$(node -p "require('./app.json').expo.version")
CODE=$(node -p "require('./app.json').expo.android?.versionCode ?? ''")
[[ -n "$CODE" ]] || die "set expo.android.versionCode in app.json"
TAG="$APP-v$VERSION"
LATEST_TAG="$APP-latest"

if (( PUBLISH )); then
  command -v gh >/dev/null || die "gh is not installed"
  if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
    die "$REPO already has $TAG; run again with --bump"
  fi
fi

BUILD_TOOLS=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
echo "Building $APP $VERSION ($CODE)"

nice -n 10 npx expo prebuild --platform android --clean --no-install >/dev/null
(
  cd android
  nice -n 10 ./gradlew assembleRelease \
    --max-workers=2 \
    -PreactNativeArchitectures=arm64-v8a \
    -Dorg.gradle.jvmargs="-Xmx3g -XX:+HeapDumpOnOutOfMemoryError" \
    --console=plain -q
)

UNSIGNED=android/app/build/outputs/apk/release/app-release.apk
[[ -f "$UNSIGNED" ]] || die "gradle finished without $UNSIGNED"

mkdir -p dist
OUT="dist/$APP-$VERSION.apk"
"$BUILD_TOOLS/apksigner" sign \
  --ks "$KEYSTORE" --ks-key-alias "$ALIAS" \
  --ks-pass env:TILTMAZE_KEY_PASS --key-pass env:TILTMAZE_KEY_PASS \
  --out "$OUT" "$UNSIGNED"
"$BUILD_TOOLS/apksigner" verify "$OUT" >/dev/null
cp "$OUT" "dist/$APP.apk"
SHA=$(shasum -a 256 "$OUT" | cut -d' ' -f1)
SIZE=$(du -h "$OUT" | cut -f1 | tr -d ' ')
echo "Signed: $OUT ($SIZE)"
echo "SHA-256: $SHA"

if (( PUBLISH )) || [[ -z "${SKIP_SMOKE:-}" ]]; then
  "$SCRIPT_DIR/smoke-android.sh" "$OUT" || die "launch smoke test failed; not publishing $OUT"
fi

if (( PUBLISH )); then
  NAME="${DISPLAY_NAME:-$APP}"
  CHANGES="changelog/$VERSION.md"
  {
    if [[ -f "$CHANGES" ]]; then
      printf "## What's new\n\n"
      cat "$CHANGES"
      printf '\n'
    fi
    printf '## Install\n\n'
    printf 'Download `%s.apk` below and open it on your phone. Android 7.0 or newer, 64-bit.\n' "$APP"
    printf 'Already installed? Install over the old version; your progress is kept.\n\n'
    printf 'SHA-256 of `%s.apk`:\n\n    %s\n' "$APP" "$SHA"
  } > "dist/notes.md"
  gh release create "$TAG" "dist/$APP.apk" --repo "$REPO" \
    --title "$NAME $VERSION for Android" --notes-file "dist/notes.md" --latest=false
  if gh release view "$LATEST_TAG" --repo "$REPO" >/dev/null 2>&1; then
    gh release edit "$LATEST_TAG" --repo "$REPO" \
      --title "$NAME (latest: $VERSION)" --notes-file "dist/notes.md"
    gh release upload "$LATEST_TAG" "dist/$APP.apk" --repo "$REPO" --clobber
  else
    gh release create "$LATEST_TAG" "dist/$APP.apk" --repo "$REPO" \
      --title "$NAME (latest: $VERSION)" --notes-file "dist/notes.md" --latest=false
  fi
  echo "Published: https://github.com/$REPO/releases/download/$LATEST_TAG/$APP.apk"
fi
