#!/usr/bin/env bash
# Invoked by Codemagic after Expo prebuild and pod install. No signing credentials.
set -euo pipefail

APP_ROOT="$(pwd -P)"
if [[ ! -f "$APP_ROOT/app.json" || ! -d "$APP_ROOT/ios" ]]; then
  echo "Ejecuta este script desde mobile después de expo prebuild y pod install." >&2
  exit 1
fi

OUTPUT="$APP_ROOT/build"
mkdir -p "$OUTPUT/logs" "$OUTPUT/ipa"

# Derive the workspace and shared app scheme instead of hardcoding Expo's
# sanitized project name. Pods live below ios/Pods and are never candidates.
WORKSPACE="$(find "$APP_ROOT/ios" -maxdepth 1 -type d -name '*.xcworkspace' -print -quit)"
if [[ -z "$WORKSPACE" ]]; then
  echo "No se encontró un .xcworkspace. Revisa la etapa pod install." >&2
  exit 1
fi
PROJECT="$(find "$APP_ROOT/ios" -maxdepth 1 -type d -name '*.xcodeproj' -print -quit)"
if [[ -z "$PROJECT" ]]; then
  echo "No se encontró el proyecto Xcode de la app." >&2
  exit 1
fi
SCHEME_FILE="$(find "$PROJECT/xcshareddata/xcschemes" -maxdepth 1 -type f -name '*.xcscheme' -print -quit)"
if [[ -z "$SCHEME_FILE" ]]; then
  echo "No se encontró el esquema compartido de la app generado por Expo." >&2
  exit 1
fi
SCHEME="$(basename "$SCHEME_FILE" .xcscheme)"

# Prevent a deceptively successful IPA that silently falls back to basic pulses.
PROVIDER="$(find "$APP_ROOT/ios" -type f -name 'ExpoModulesProvider.swift' -exec grep -q 'HapticMovieModule' {} \; -print -quit)"
if [[ -z "$PROVIDER" ]]; then
  echo "HapticMovieModule no está enlazado. Revisa modules/haptic-movie y pod install." >&2
  exit 1
fi

echo "Workspace: $WORKSPACE"
echo "Esquema: $SCHEME"
echo "Core Haptics local: $PROVIDER"

xcodebuild \
  -workspace "$WORKSPACE" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$OUTPUT/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY= \
  DEVELOPMENT_TEAM= \
  build 2>&1 | tee "$OUTPUT/logs/xcodebuild.log"

PRODUCTS="$OUTPUT/DerivedData/Build/Products/Release-iphoneos"
APP="$(find "$PRODUCTS" -maxdepth 1 -type d -name '*.app' -print -quit)"
if [[ -z "$APP" || ! -f "$APP/Info.plist" ]]; then
  echo "Xcode no produjo una app de iPhone válida." >&2
  exit 1
fi
if [[ ! -s "$APP/main.jsbundle" ]]; then
  echo "Falta main.jsbundle: la versión Release debe incluir JavaScript para funcionar sin Metro." >&2
  exit 1
fi
EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")"
if [[ ! -f "$APP/$EXECUTABLE" ]]; then
  echo "Falta el ejecutable de la app." >&2
  exit 1
fi
xcrun lipo -verify_arch arm64 "$APP/$EXECUTABLE"

# A fresh staging path avoids including stale files when the script is rerun.
STAGING="$(mktemp -d "$OUTPUT/payload.XXXXXX")"
mkdir -p "$STAGING/Payload"
ditto "$APP" "$STAGING/Payload/$(basename "$APP")"
IPA="$OUTPUT/ipa/HapticStudio-unsigned.ipa"
if [[ -f "$IPA" ]]; then
  echo "El IPA de salida ya existe. Usa un directorio de trabajo nuevo para recompilar." >&2
  exit 1
fi
(
  cd "$STAGING"
  ditto -c -k --keepParent Payload "$IPA"
)
unzip -t "$IPA" > "$OUTPUT/logs/ipa-validation.log"
shasum -a 256 "$IPA" | tee "$OUTPUT/logs/ipa-sha256.log"

node --input-type=module - "$OUTPUT/ipa/build-info.json" "$SCHEME" <<'NODE'
import fs from 'node:fs';
const pkg = JSON.parse(fs.readFileSync('package.json', 'utf8'));
const info = {
  application: 'Haptic Studio', version: pkg.version,
  artifact: 'HapticStudio-unsigned.ipa', signed: false,
  platform: 'iphoneos', architecture: 'arm64', configuration: 'Release',
  scheme: process.argv[3], expo: pkg.dependencies.expo,
  commit: process.env.CM_COMMIT || null,
  builtAt: new Date().toISOString(),
  install: 'Firmar e instalar desde Windows con Sideloadly y tu cuenta de Apple.'
};
fs.writeFileSync(process.argv[2], JSON.stringify(info, null, 2) + '\n');
NODE

echo "Listo: $IPA"
echo "Este IPA no está firmado. No se instala abriéndolo directamente en el iPhone."
