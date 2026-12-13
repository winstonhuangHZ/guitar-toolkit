#!/usr/bin/env bash
# Produce a native, ad-hoc signed macOS beta archive from the current checkout.
set -euo pipefail

tag="${1:-}"
arch="${2:-}"
if [[ "$(uname -s)" != Darwin || ! "$tag" =~ ^v0\.[0-9]+\.[0-9]+$ || ! "$arch" =~ ^(arm64|x86_64)$ ]]; then
  echo "Usage on macOS: $0 v0.MAJOR.MINOR (arm64|x86_64)" >&2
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
test -x "$binary"
[[ "$(lipo -archs "$binary")" == "$arch" ]]
test -f "$res/AppIcon.icns"
test -d "$res/GuitarTuner_GuitarTunerUI.bundle"
mkdir -p "$res/Licences"
cp LICENSE "$res/Licences/Guitar-Toolkit-MIT.txt"
cp ThirdParty/README.md "$res/Licences/Third-Party-Notices.md"
cp ThirdParty/chords-db/LICENSE "$res/Licences/chords-db-LICENSE.txt"
cp ThirdParty/dadabe/LICENSE "$res/Licences/dadabe-LICENSE.txt"
for language in en zh-Hans; do
  test -f "$res/$language.lproj/InfoPlist.strings"
  test -f "$res/GuitarTuner_GuitarTunerUI.bundle/Contents/Resources/$language.lproj/Localizable.strings"
done

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${tag#v}" "$plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${tag#v}" "$plist"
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
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$extracted/Contents/Info.plist")" == "${tag#v}" ]]
[[ "$(lipo -archs "$extracted/Contents/MacOS/GuitarTuner")" == "$arch" ]]
printf 'Packaged %s\n' "$archive"
