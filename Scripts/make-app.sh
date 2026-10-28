#!/bin/bash
# Builds the release binary and assembles a menu-bar .app bundle in ~/Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="$HOME/Applications/TimeTracker.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/TimeTracker "$APP/Contents/MacOS/TimeTracker"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>TimeTracker</string>
  <key>CFBundleIdentifier</key><string>com.launchbridge.timetracker</string>
  <key>CFBundleName</key><string>TimeTracker</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Installed: $APP"
echo "Launch it, then enable 'Launch at Login' from its menu."

OLD="$HOME/Applications/FareAudit TimeTracker.app"
if [ -d "$OLD" ]; then
  echo "The app was renamed. Quit the old 'FareAudit TimeTracker', delete $OLD,"
  echo "and re-enable 'Launch at Login' from the new app's menu."
fi
