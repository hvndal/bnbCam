#!/usr/bin/env bash
# Installs XcodeGen if it is missing, then generates BeforeCam.xcodeproj from project.yml.
# Runs on any Mac: an Expo macOS worker, a GitHub macOS runner or your own machine.
#   bash tools/ci/generate-project.sh
set -euo pipefail

cd "$(dirname "$0")/../.."

if [ "$(uname -s)" != "Darwin" ]; then
  echo "error: this needs macOS with Xcode. On Windows or Linux, use the Expo or GitHub route in README.md." >&2
  exit 1
fi

echo "== Xcode"
xcodebuild -version

XCODEGEN="$(command -v xcodegen || true)"

if [ -z "$XCODEGEN" ] && command -v brew >/dev/null 2>&1; then
  echo "== Installing XcodeGen with Homebrew"
  HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install xcodegen || true
  XCODEGEN="$(command -v xcodegen || true)"
fi

if [ -z "$XCODEGEN" ]; then
  # Fallback: the official release archive, unpacked next to the build output.
  echo "== Installing XcodeGen from its GitHub release"
  mkdir -p build/tools
  curl -fsSL --retry 3 -o build/tools/xcodegen.zip \
    https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
  rm -rf build/tools/xcodegen
  unzip -q -o build/tools/xcodegen.zip -d build/tools
  XCODEGEN="$PWD/build/tools/xcodegen/bin/xcodegen"
  chmod +x "$XCODEGEN"
fi

echo "== XcodeGen $("$XCODEGEN" --version)"
"$XCODEGEN" generate
test -d BeforeCam.xcodeproj
echo "== Generated BeforeCam.xcodeproj"
