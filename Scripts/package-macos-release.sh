#!/usr/bin/env bash
# Produce a native, ad-hoc signed macOS beta archive from the current checkout.
set -euo pipefail

tag="${1:-}"
arch="${2:-}"
if [[ "$(uname -s)" != Darwin || ! "$tag" =~ ^v0\.[0-9]+\.[0-9]+(-rc\.[1-9][0-9]*)?$ || ! "$arch" =~ ^(arm64|x86_64)$ ]]; then
  echo "Usage on macOS: $0 v0.MINOR.PATCH[-rc.N] (arm64|x86_64)" >&2
  exit 2
fi
if [[ "$(uname -m)" != "$arch" ]]; then
  echo "Wrong runner architecture; expected $arch" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
bash Scripts/make-macos-app.sh release

app="build/Guitar Toolkit.app"
binary="$app/Contents/MacOS/GuitarTuner"
plist="$app/Contents/Info.plist"
res="$app/Contents/Resources"
require_file() {
  [[ -f "$1" ]] || { echo "Missing required package file: $1" >&2; exit 1; }
}
require_file "$binary"
actual_arch="$(lipo -archs "$binary")"
[[ "$actual_arch" == "$arch" ]] || { echo "Expected $arch, got $actual_arch" >&2; exit 1; }
require_file "$res/AppIcon.icns"
ui_bundle="$res/GuitarTuner_GuitarTunerUI.bundle"
ui_resources=""
for candidate in "$ui_bundle/Contents/Resources" "$ui_bundle" "$ui_bundle/Resources"; do
  if [[ -f "$candidate/en.lproj/Localizable.strings" ]]; then
    ui_resources="$candidate"
    break
  fi
done
if [[ -z "$ui_resources" ]]; then
  echo "Cannot locate SwiftPM UI resources in $ui_bundle" >&2
  find "$res" -maxdepth 5 -print >&2
  exit 1
fi
mkdir -p "$res/Licences"
cp LICENSE "$res/Licences/Guitar-Toolkit-MIT.txt"
cp ThirdParty/README.md "$res/Licences/Third-Party-Notices.md"
cp ThirdParty/chords-db/LICENSE "$res/Licences/chords-db-LICENSE.txt"
cp ThirdParty/dadabe/LICENSE "$res/Licences/dadabe-LICENSE.txt"
for language in en zh-Hans; do
  require_file "$res/$language.lproj/InfoPlist.strings"
  require_file "$ui_resources/$language.lproj/Localizable.strings"
done

# Apple requires a numeric short version; retain the full RC identity separately.
short_version="${tag#v}"
short_version="${short_version%%-*}"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $short_version" "$plist"
/usr/libexec/PlistBuddy -c "Add :GuitarToolkitReleaseTag string $tag" "$plist"
build_number="${GITHUB_RUN_NUMBER:-1}"
[[ "$build_number" =~ ^[1-9][0-9]*$ ]]
revision="$(git rev-parse HEAD)"
if [[ -n "${GITHUB_SHA:-}" && "$revision" != "$GITHUB_SHA" ]]; then
  echo "Package checkout does not match the GitHub Actions commit" >&2
  exit 1
fi
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$plist"
/usr/libexec/PlistBuddy -c "Add :GuitarToolkitGitCommit string $revision" "$plist"
plutil -lint "$plist"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"

mkdir -p build/release
archive="$ROOT/build/release/Guitar-Toolkit-$tag-macos-$arch.zip"
rm -f "$archive"
ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$archive" "$tmp"
extracted="$tmp/Guitar Toolkit.app"
codesign --verify --strict --deep "$extracted"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$extracted/Contents/Info.plist")" == "$short_version" ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :GuitarToolkitReleaseTag' "$extracted/Contents/Info.plist")" == "$tag" ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :GuitarToolkitGitCommit' "$extracted/Contents/Info.plist")" == "$revision" ]]
[[ "$(lipo -archs "$extracted/Contents/MacOS/GuitarTuner")" == "$arch" ]]
printf 'Packaged %s\n' "$archive"
