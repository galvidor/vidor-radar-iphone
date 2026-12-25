#!/bin/bash
# Uso: montar.sh iphoneos|iphonesimulator
set -euo pipefail
P=$1; A="$RUNNER_TEMP/$P/Payload/VidorRadar.app"; rm -rf "$A"; mkdir -p "$A"
[ "$P" = iphoneos ] && ALVO=arm64-apple-ios16.0 || ALVO=arm64-apple-ios16.0-simulator
xcrun -sdk "$P" swiftc -swift-version 5 -O -parse-as-library -module-name VidorRadar -target "$ALVO" app/App.swift app/Motor.swift -o "$A/VidorRadar"
cp app/Info.plist app/ponte.js "$A/"; cp -R web "$A/web"
if [ "$P" = iphonesimulator ]; then
  plutil -replace CFBundleSupportedPlatforms -json '["iPhoneSimulator"]' "$A/Info.plist"; plutil -replace DTPlatformName -string iphonesimulator "$A/Info.plist"
fi
plutil -replace DTSDKName -string "$P$(xcrun -sdk "$P" --show-sdk-version)" "$A/Info.plist"
plutil -replace CFBundleVersion -string "${GITHUB_RUN_NUMBER:-1}" "$A/Info.plist"
cp icones/*.png "$A/"
printf 'APPL????' > "$A/PkgInfo"
echo "$A"
