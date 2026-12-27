#!/usr/bin/env bash
set -euo pipefail

# Build, Developer ID sign, notarize, staple, and publish an Apple Silicon (arm64)
# DMG release for OpenPorts to GitHub Releases.
#
# Usage:
#   ./scripts/release.sh v0.2.0
#   ./scripts/release.sh v0.2.0-beta.1
#   ./scripts/release.sh v0.2.0 --dry-run      # build/sign/notarize locally, skip GitHub publish
#   ./scripts/release.sh v0.2.0 --skip-tests   # skip swift test before archiving
#
# Environment overrides:
#   APPLE_TEAM_ID             (default: KFAF8589CA)
#   SIGN_IDENTITY             (default: Developer ID Application: Ratnesh Jain (KFAF8589CA))
#   NOTARY_KEYCHAIN_PROFILE   (default: ASC_NOTARY_SCRIPT)
#   GITHUB_REPO               (default: ratnesh-jain/OpenPorts)

usage() {
  sed -n '3,16p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
}

if [ $# -lt 1 ]; then
  usage
fi

RAW_TAG="$1"
shift

DRY_RUN=false
SKIP_TESTS=false
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=true ;;
    --skip-tests) SKIP_TESTS=true ;;
    -h|--help) usage ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      ;;
  esac
  shift
done

if [[ ! "$RAW_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
  echo "Error: tag '$RAW_TAG' must follow semver format (e.g. v0.2.0 or v0.2.0-beta.1)" >&2
  exit 1
fi

APP_VERSION="${RAW_TAG#v}"
MARKETING_VERSION="${APP_VERSION%%-*}"
BUILD_NUMBER="$(git rev-list --count HEAD)"
IS_PRERELEASE=false
if [[ "$APP_VERSION" == *-* ]]; then
  IS_PRERELEASE=true
fi

APPLE_TEAM_ID="${APPLE_TEAM_ID:-KFAF8589CA}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application: Ratnesh Jain (${APPLE_TEAM_ID})}"
NOTARY_KEYCHAIN_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-ASC_NOTARY_SCRIPT}"
GITHUB_REPO="${GITHUB_REPO:-ratnesh-jain/OpenPorts}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="/tmp/openports-release-${APP_VERSION}"
ARCHIVE="$WORK/OpenPorts.xcarchive"
DERIVED_DATA="$WORK/DerivedData"
STAGING="$WORK/dmg-staging"
DMG_NAME="OpenPorts-${APP_VERSION}-arm64.dmg"
DMG_PATH="$WORK/$DMG_NAME"
CHECKSUM_PATH="${DMG_PATH}.sha256"
SUBMISSION_JSON="$WORK/notary-submission.json"

cd "$REPO_ROOT"

if [ "$SKIP_TESTS" = false ]; then
  echo "==> Running unit and snapshot tests..."
  swift test --package-path OpenPortsPackage
fi

echo "==> Preparing workspace at $WORK..."
rm -rf "$WORK"
mkdir -p "$WORK" "$STAGING"

echo "==> Archiving OpenPorts $RAW_TAG (MARKETING_VERSION=$MARKETING_VERSION, build=$BUILD_NUMBER)..."
xcodebuild \
  -project OpenPorts.xcodeproj \
  -scheme OpenPorts \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DERIVED_DATA" \
  -archivePath "$ARCHIVE" \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  MARKETING_VERSION="$MARKETING_VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
  ENABLE_HARDENED_RUNTIME=YES \
  OTHER_CODE_SIGN_FLAGS="--timestamp" \
  archive

APP_PATH="$ARCHIVE/Products/Applications/OpenPorts.app"
echo "==> Verifying app signature..."
codesign --verify --deep --strict --verbose=2 "$APP_PATH"

echo "==> Creating and signing $DMG_NAME..."
cp -R "$APP_PATH" "$STAGING/OpenPorts.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
  -volname "OpenPorts" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH"

codesign --sign "$SIGN_IDENTITY" --timestamp "$DMG_PATH"
codesign --verify --strict --verbose=2 "$DMG_PATH"

echo "==> Submitting to Apple Notarization (profile: $NOTARY_KEYCHAIN_PROFILE)..."
xcrun notarytool submit "$DMG_PATH" \
  --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" \
  --wait \
  --output-format json > "$SUBMISSION_JSON"

cat "$SUBMISSION_JSON"
SUBMISSION_ID="$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("id",""))' "$SUBMISSION_JSON")"
STATUS="$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$SUBMISSION_JSON")"

if [ "$STATUS" != "Accepted" ]; then
  echo "Error: Notarization failed with status: $STATUS" >&2
  if [ -n "$SUBMISSION_ID" ]; then
    xcrun notarytool log "$SUBMISSION_ID" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" || true
  fi
  exit 1
fi

echo "==> Stapling and validating..."
xcrun stapler staple "$DMG_PATH"
xcrun stapler validate "$DMG_PATH"
spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG_PATH"

echo "==> Generating SHA-256 checksum..."
(cd "$WORK" && shasum -a 256 "$DMG_NAME" > "${DMG_NAME}.sha256")
SHA256="$(awk '{print $1}' "$CHECKSUM_PATH")"
echo "$SHA256  $DMG_NAME"

if [ "$DRY_RUN" = true ]; then
  echo "==> Dry run complete. Artifacts left at:"
  echo "    $DMG_PATH"
  echo "    $CHECKSUM_PATH"
  exit 0
fi

echo "==> Publishing GitHub Release $RAW_TAG..."
RELEASE_ARGS=(
  "$RAW_TAG"
  "$DMG_PATH"
  "$CHECKSUM_PATH"
  --repo "$GITHUB_REPO"
  --target "$(git branch --show-current)"
  --title "OpenPorts $RAW_TAG"
  --generate-notes
)
if [ "$IS_PRERELEASE" = true ]; then
  RELEASE_ARGS+=(--prerelease)
fi
LATEST_TAG="$(git describe --tags --abbrev=0 2>/dev/null || true)"
if [ -n "$LATEST_TAG" ] && [ "$LATEST_TAG" != "$RAW_TAG" ]; then
  RELEASE_ARGS+=(--notes-start-tag "$LATEST_TAG")
fi

gh release create "${RELEASE_ARGS[@]}"

echo "==> Release complete: https://github.com/${GITHUB_REPO}/releases/tag/${RAW_TAG}"
