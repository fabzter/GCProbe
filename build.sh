#!/usr/bin/env bash
# GCProbe build script — compiles the probe, bundles it as a .app, ad-hoc signs it.
#
# Why the signing matters: unsigned executables get EMPTY controller lists from
# the GameController framework on modern macOS — no error, just nothing. The
# ad-hoc signature (plus .app bundle) is what makes the probe see controllers
# without needing Input Monitoring permission. See README.md.

set -euo pipefail

cd "$(dirname "$0")"

echo "[build] compiling…"
swiftc Sources/main.swift \
    -o build/GCProbe \
    -framework GameController -framework AppKit \
    -O 2>&1 | grep -v -i 'deprecat' || true

echo "[build] bundling…"
mkdir -p build/GCProbe.app/Contents/MacOS
cp build/GCProbe build/GCProbe.app/Contents/MacOS/

cat > build/GCProbe.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>GCProbe</string>
  <key>CFBundleIdentifier</key><string>com.gcprobe.app</string>
  <key>CFBundleName</key><string>GCProbe</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
</dict>
</plist>
PLIST

echo "[build] ad-hoc signing…"
codesign --force --deep --sign - build/GCProbe.app

echo "[build] done: build/GCProbe.app"
echo "        run:  open build/GCProbe.app"
