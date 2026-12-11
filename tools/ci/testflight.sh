#!/usr/bin/env bash
# Archives BeforeCam, signs it with Apple's automatic cloud signing and uploads it to TestFlight.
# Runs on any Mac with Xcode 26: an Expo macOS worker, a GitHub macOS runner or your own machine.
# Run tools/ci/generate-project.sh first.
#
# Needs four values in the environment (see README.md, "Apple keys"):
#   ASC_KEY_ID      Key ID of the App Store Connect API key
#   ASC_ISSUER_ID   Issuer ID shown above the keys list
#   ASC_KEY_P8      the .p8 key: a path to the file, its full text, or its base64
#   APPLE_TEAM_ID   10-character Team ID
# Optional:
#   BUILD_NUMBER    build number to upload (default: UTC date and time, for example 2612111730)
#
#   bash tools/ci/testflight.sh
set -uo pipefail

cd "$(dirname "$0")/../.."
mkdir -p build/logs build/keys

missing=0
for v in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
  if [ -z "${!v:-}" ]; then
    echo "error: $v is not set. Add it as an environment variable (README.md, \"Apple keys\")."
    missing=1
  fi
done
[ "$missing" -eq 0 ] || exit 1

# The key never goes into the log. It is written to build/keys, which git ignores.
KEY_PATH="$PWD/build/keys/AuthKey_${ASC_KEY_ID}.p8"
if [ -f "$ASC_KEY_P8" ]; then
  cp "$ASC_KEY_P8" "$KEY_PATH"                                   # a file path (Expo "file" variable)
elif printf '%s' "$ASC_KEY_P8" | grep -q "BEGIN PRIVATE KEY"; then
  # The text of the file. Rebuild it so that real line breaks, "\n" and pasted spaces all work.
  body="$(printf '%b' "$ASC_KEY_P8" | sed -e 's/-----BEGIN PRIVATE KEY-----//' -e 's/-----END PRIVATE KEY-----//' | tr -d '[:space:]')"
  { echo "-----BEGIN PRIVATE KEY-----"; printf '%s\n' "$body" | fold -w 64; echo "-----END PRIVATE KEY-----"; } > "$KEY_PATH"
else
  # base64 of the file (GNU and macOS spell the flag differently)
  printf '%s' "$ASC_KEY_P8" | tr -d '[:space:]' | base64 --decode > "$KEY_PATH" 2>/dev/null \
    || printf '%s' "$ASC_KEY_P8" | tr -d '[:space:]' | base64 -D > "$KEY_PATH" 2>/dev/null \
    || true
fi
chmod 600 "$KEY_PATH"
if ! grep -q "BEGIN PRIVATE KEY" "$KEY_PATH"; then
  echo "error: ASC_KEY_P8 is not a .p8 key. Paste the whole file, or its base64, or give the file's path."
  rm -f "$KEY_PATH"
  exit 1
fi
trap 'rm -f "$KEY_PATH"' EXIT

BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%y%m%d%H%M)}"
ARCHIVE="$PWD/build/BeforeCam.xcarchive"
echo "== Archiving build $BUILD_NUMBER"

xcodebuild archive \
  -project BeforeCam.xcodeproj \
  -scheme BeforeCam \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE" \
  -derivedDataPath build/DerivedData \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGN_STYLE=Automatic \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  > build/logs/archive.log 2>&1
grep -E "error:|\*\* ARCHIVE" build/logs/archive.log | sort -u | head -200
if ! grep -q "ARCHIVE SUCCEEDED" build/logs/archive.log; then
  echo "error: archive failed. Full log: build/logs/archive.log"
  echo "== Last 60 lines of the log"
  tail -60 build/logs/archive.log
  exit 1
fi

cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>${APPLE_TEAM_ID}</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

echo "== Exporting and uploading to App Store Connect"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  > build/logs/export.log 2>&1
export_status=$?
grep -E "error:|\*\* EXPORT|Upload|upload" build/logs/export.log | sort -u | head -100
if [ "$export_status" -ne 0 ] || ! grep -q "EXPORT SUCCEEDED" build/logs/export.log; then
  echo "error: export or upload failed. Full log: build/logs/export.log"
  echo "== Last 60 lines of the log"
  tail -60 build/logs/export.log
  exit 1
fi

echo "== Uploaded build $BUILD_NUMBER. It shows in App Store Connect > TestFlight after Apple processes it (5 to 30 minutes)."
