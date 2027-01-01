#!/bin/bash
# Compila Planeo y arma dist/Planeo.app.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="0.4.0"
swift build -c release
APP=dist/Planeo.app
rm -rf dist && mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Planeo" "$APP/Contents/MacOS/Planeo"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Planeo</string>
  <key>CFBundleIdentifier</key><string>io.github.onlinesales345.planeo</string>
  <key>CFBundleName</key><string>Planeo</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>es</string>
  <key>CFBundleLocalizations</key><array><string>es</string><string>en</string></array>
  <key>NSMicrophoneUsageDescription</key><string>Planeo usa el micrófono para dictarle tareas.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Planeo convierte tu voz en texto.</string>
</dict></plist>
PLIST
# Con un certificado propio llamado "Planeo Local Signing" macOS conserva los permisos entre versiones.
# Sin él se firma ad-hoc y hay que volver a darlos en cada compilación.
IDENTITY="-"
security find-identity -p codesigning | grep -q '"Planeo Local Signing"' && IDENTITY="Planeo Local Signing"
IDENTITY="${SIGN_IDENTITY:-$IDENTITY}"
codesign --force --sign "$IDENTITY" "$APP"
(cd dist && ditto -c -k --keepParent Planeo.app Planeo.zip)
echo "Listo: $APP"
