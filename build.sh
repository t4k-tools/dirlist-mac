#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/DirList Mac.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp Resources/DirList.icns Resources/it.ext Resources/en.ext "$app/Contents/Resources/"
plutil -extract guideMarkdown raw -o "$app/Contents/Resources/Guida.md" Resources/it.ext
plutil -extract guideMarkdown raw -o "$app/Contents/Resources/Guide.md" Resources/en.ext
# Keep the existing standalone Italian guide in sync with its language catalog.
if ! cmp -s "$app/Contents/Resources/Guida.md" Resources/Guida.md; then
    cp "$app/Contents/Resources/Guida.md" Resources/Guida.md
fi
xcrun swiftc -O -module-cache-path "${TMPDIR:-/tmp}/dirlist-swift-modules" \
    -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o "$app/Contents/MacOS/DirListMac"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/ditto --norsrc --noextattr "$app" "DirList Mac.app"
touch "DirList Mac.app"
/usr/bin/codesign --verify --strict "DirList Mac.app"
