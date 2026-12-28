#!/usr/bin/env bash
#
# Local fallback for the Release GitHub Actions workflow.
#
# Builds the Release arm64 app and cores with a temporary Info.plist version
# injection (restored on exit), packages the app zip, generates the arm64 core
# feed, and creates a Sparkle appcast signed with the local Keychain key
# account "openemu-next".
#
# By default this only writes artifacts to dist/ and does not upload anything.
# Pass --publish to update the GitHub "update-feed", version, and "cores"
# releases with the gh CLI.

set -euo pipefail

usage() {
    cat <<'EOF'
Usage: Scripts/local-release.sh [options]

Build local OpenEmu Next Release artifacts (arm64 app zip, signed appcast and
core feed) in dist/. With --publish, also upload them to GitHub Releases.

Options:
  --version <version>   Release version without leading v (default: exact tag
                        at HEAD with its leading v stripped)
  --build <number>      Numeric CFBundleVersion (default: git rev-list --count HEAD)
  --prerelease          Force the GitHub release to be marked prerelease
  --publish             Upload app zip/appcast/core feed to GitHub Releases
  -h, --help            Show this help

Environment:
  REPOSITORY            GitHub repository owner/name (default: whepper/OpenEmu-Next)
  EXPECTED_CORES        Expected number of core plugins (default: 18)
EOF
}

VERSION=""
BUILD=""
PUBLISH=false
FORCE_PRERELEASE=false
REPOSITORY="${REPOSITORY:-whepper/OpenEmu-Next}"
EXPECTED_CORES="${EXPECTED_CORES:-18}"

while (($#)); do
    case "$1" in
        --version)
            [[ $# -ge 2 ]] || { echo "error: --version requires a value" >&2; exit 2; }
            VERSION="$2"
            shift 2
            ;;
        --build)
            [[ $# -ge 2 ]] || { echo "error: --build requires a value" >&2; exit 2; }
            BUILD="$2"
            shift 2
            ;;
        --prerelease)
            FORCE_PRERELEASE=true
            shift
            ;;
        --publish)
            PUBLISH=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown argument: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

if [[ -z "$VERSION" ]]; then
    HEAD_TAG="$(git describe --tags --exact-match HEAD 2>/dev/null || true)"
    if [[ -z "$HEAD_TAG" ]]; then
        echo "error: HEAD has no exact tag; pass --version <version> or tag the commit first." >&2
        exit 1
    fi
    VERSION="$HEAD_TAG"
fi
VERSION="${VERSION#v}"
TAG="v${VERSION}"

if ! [[ "$VERSION" =~ ^[0-9A-Za-z._-]+$ ]]; then
    echo "error: invalid release version: ${VERSION}" >&2
    exit 1
fi

if [[ -z "$BUILD" ]]; then
    BUILD="$(git rev-list --count HEAD)"
fi
if ! [[ "$BUILD" =~ ^[0-9]+$ ]]; then
    echo "error: CFBundleVersion must be numeric, got: ${BUILD}" >&2
    exit 1
fi

PRERELEASE=false
VERSION_LOWER="$(printf '%s' "$VERSION" | tr '[:upper:]' '[:lower:]')"
if [[ "$VERSION_LOWER" =~ (alpha|beta|rc) || "$FORCE_PRERELEASE" == true ]]; then
    PRERELEASE=true
fi

if ! git diff --quiet || ! git diff --cached --quiet; then
    echo "error: working tree has uncommitted tracked changes; commit or stash them first." >&2
    exit 1
fi

INFO_PLIST="OpenEmu/OpenEmu-Info.plist"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openemu-local-release.XXXXXX")"
USER_LIBRARY_DIR="${TMP_DIR}/user-library"
mkdir -p "$USER_LIBRARY_DIR"
INFO_PLIST_BACKUP="${TMP_DIR}/OpenEmu-Info.plist"
cp "$INFO_PLIST" "$INFO_PLIST_BACKUP"

restore() {
    if [[ -f "$INFO_PLIST_BACKUP" ]]; then
        cp "$INFO_PLIST_BACKUP" "$INFO_PLIST"
    fi
    rm -rf "$TMP_DIR"
}
trap restore EXIT INT TERM

echo "Building OpenEmu Next ${VERSION} (build ${BUILD}, tag ${TAG}, prerelease=${PRERELEASE})"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD}" "$INFO_PLIST"

xcodebuild -workspace "OpenEmu.xcworkspace" -scheme "OpenEmu + Cores" \
    -configuration Release -sdk macosx \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath DerivedData \
    ARCHS=arm64 EXCLUDED_ARCHS='x86_64' \
    MACOSX_DEPLOYMENT_TARGET=27.0 \
    CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=YES \
    USER_LIBRARY_DIR="${USER_LIBRARY_DIR}"

APP_DIR="${repo_root}/DerivedData/Build/Products/Release"
DIST_DIR="${repo_root}/dist"
ZIP_NAME="OpenEmu-${VERSION}.zip"

rm -rf "${DIST_DIR}/cores"
mkdir -p "${DIST_DIR}"
rm -f "${DIST_DIR}/${ZIP_NAME}"
ditto -c -k --sequesterRsrc --keepParent "${APP_DIR}/OpenEmu.app" "${DIST_DIR}/${ZIP_NAME}"

python3 Scripts/generate_core_feed.py \
    --products-dir "${APP_DIR}" \
    --output-dir "${DIST_DIR}/cores" \
    --repository "${REPOSITORY}" \
    --tag cores \
    --expected-cores "${EXPECTED_CORES}"

GENERATE_APPCAST="$(find "${repo_root}/DerivedData/SourcePackages/artifacts" -type f -name generate_appcast -print -quit)"
if [[ -z "${GENERATE_APPCAST}" || ! -x "${GENERATE_APPCAST}" ]]; then
    echo "error: could not locate Sparkle generate_appcast under DerivedData/SourcePackages/artifacts" >&2
    exit 1
fi
SPARKLE_BIN="$(dirname "${GENERATE_APPCAST}")"

FEED_DIR="${DIST_DIR}/feed-work"
rm -rf "${FEED_DIR}"
mkdir -p "${FEED_DIR}/archives"

if command -v gh >/dev/null 2>&1; then
    if gh release download update-feed --repo "${REPOSITORY}" \
        --pattern appcast.xml --dir "${FEED_DIR}" --clobber >/dev/null 2>&1; then
        echo "Downloaded existing appcast.xml; prior release history will be preserved."
    else
        rm -f "${FEED_DIR}/appcast.xml"
        echo "No existing appcast.xml downloaded; generating a fresh feed."
    fi
else
    echo "gh CLI not found; generating appcast without prior feed history."
fi

cp "${DIST_DIR}/${ZIP_NAME}" "${FEED_DIR}/archives/${ZIP_NAME}"
if [[ -f "${FEED_DIR}/appcast.xml" ]]; then
    cp "${FEED_DIR}/appcast.xml" "${FEED_DIR}/archives/appcast.xml"
fi

"${SPARKLE_BIN}/generate_appcast" "${FEED_DIR}/archives" \
    --account openemu-next \
    --download-url-prefix "https://github.com/${REPOSITORY}/releases/download/${TAG}/" \
    --link "https://github.com/${REPOSITORY}" \
    -o "${FEED_DIR}/archives/appcast.xml"

if ! grep -q "${ZIP_NAME}" "${FEED_DIR}/archives/appcast.xml"; then
    echo "error: generated appcast does not reference ${ZIP_NAME}" >&2
    exit 1
fi
cp "${FEED_DIR}/archives/appcast.xml" "${DIST_DIR}/appcast.xml"

if $PUBLISH; then
    command -v gh >/dev/null 2>&1 || { echo "error: --publish requires the gh CLI" >&2; exit 1; }

    if ! gh release view update-feed --repo "${REPOSITORY}" >/dev/null 2>&1; then
        gh release create update-feed \
            --repo "${REPOSITORY}" \
            --title "OpenEmu Next Update Feed" \
            --notes "Rolling Sparkle appcast feed for OpenEmu Next. Maintained by the release workflow; do not delete." \
            --prerelease
    fi

    RELEASE_ARGS=(
        "${TAG}" "${DIST_DIR}/${ZIP_NAME}"
        --repo "${REPOSITORY}"
        --title "OpenEmu Next ${VERSION}"
        --generate-notes
    )
    if $PRERELEASE; then
        RELEASE_ARGS+=(--prerelease)
    fi
    gh release create "${RELEASE_ARGS[@]}"

    gh release upload update-feed "${DIST_DIR}/appcast.xml" \
        --repo "${REPOSITORY}" --clobber

    if ! gh release view cores --repo "${REPOSITORY}" >/dev/null 2>&1; then
        gh release create cores \
            --repo "${REPOSITORY}" \
            --title "OpenEmu Next Core Feed" \
            --notes "Rolling core feed (manifest, appcasts, arm64 core zips) for OpenEmu Next. Maintained by the release workflow; do not delete." \
            --prerelease
    fi

    shopt -s nullglob
    zips=("${DIST_DIR}/cores"/*.zip)
    appcasts=("${DIST_DIR}/cores"/*_appcast.xml)
    if [[ ${#zips[@]} -eq 0 || ${#appcasts[@]} -eq 0 || ! -f "${DIST_DIR}/cores/oecores.xml" ]]; then
        echo "error: core feed artifacts are incomplete in ${DIST_DIR}/cores" >&2
        exit 1
    fi

    # Replace same-named core zips with the current build artifacts so the
    # feed metadata and archive contents stay consistent. Differently named
    # older-version zips remain untouched on the release.
    for zip in "${zips[@]}"; do
        asset_name="$(basename "${zip}")"
        echo "Uploading current core archive ${asset_name}"
        gh release upload cores "${zip}" --repo "${REPOSITORY}" --clobber
    done

    # Publish appcasts first, then the manifest, and clobber XMLs so readers
    # only switch to the new feed after all referenced core zips exist.
    gh release upload cores "${appcasts[@]}" --repo "${REPOSITORY}" --clobber
    gh release upload cores "${DIST_DIR}/cores/oecores.xml" --repo "${REPOSITORY}" --clobber
fi

echo "Local release artifacts:"
echo "  ${DIST_DIR}/${ZIP_NAME}"
echo "  ${DIST_DIR}/appcast.xml"
echo "  ${DIST_DIR}/cores/oecores.xml"
if ! $PUBLISH; then
    echo "Nothing was uploaded. Re-run with --publish to update GitHub Releases."
fi
