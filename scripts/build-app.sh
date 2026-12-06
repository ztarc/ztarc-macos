#!/usr/bin/env bash
# Build ZTARC.app from the staged, branded tree.
#
# Two steps that must happen in this order. The Go core is a c-archive built by
# upstream's own Makefile and linked in via LIBRARY_SEARCH_PATHS/-lpangolin;
# there is no shell-script build phase in the Xcode project, so nothing makes
# xcodebuild wait for it. Running xcodebuild first fails at link time with a
# missing-symbol error that says nothing about Go.
#
# Signing is passed as command-line overrides rather than written into the staged
# project, so the tree stays signing-agnostic and turning on a real identity is
# setting environment variables, not editing anything. See the block below.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DST="$ROOT/build/src"

# shellcheck disable=SC1091
. "$ROOT/scripts/brand.sh"
ztarc_brand

[ -d "$DST" ] || { echo "nothing staged — run scripts/rebrand.sh" >&2; exit 1; }

# Validate signing inputs before spending time building Go. Profiles are selected
# per target: one profile cannot authorize both explicit bundle identifiers.
: "${ZTARC_CODE_SIGN_IDENTITY:=-}"
: "${ZTARC_TEAM_ID:=}"
: "${ZTARC_APP_PROVISIONING_PROFILE:=${ZTARC_PROVISIONING_PROFILE:-}}"
: "${ZTARC_EXTENSION_PROVISIONING_PROFILE:=}"
: "${ZTARC_BUILD_ACTION:=build}"
if [ "$ZTARC_CODE_SIGN_IDENTITY" = "-" ]; then
    : "${ZTARC_HARDENED_RUNTIME:=NO}"
else
    : "${ZTARC_HARDENED_RUNTIME:=YES}"
    if [ -z "$ZTARC_TEAM_ID" ] || [ -z "$ZTARC_APP_PROVISIONING_PROFILE" ] || \
       [ -z "$ZTARC_EXTENSION_PROVISIONING_PROFILE" ]; then
        echo "Signed builds require ZTARC_TEAM_ID and two installed profile names or UUIDs:" >&2
        echo "  ZTARC_APP_PROVISIONING_PROFILE ($BRAND_BUNDLE_ID)" >&2
        echo "  ZTARC_EXTENSION_PROVISIONING_PROFILE ($BRAND_EXT_BUNDLE_ID)" >&2
        exit 1
    fi
    if [ "$ZTARC_APP_PROVISIONING_PROFILE" = "$ZTARC_EXTENSION_PROVISIONING_PROFILE" ]; then
        echo "The app and extension must use different provisioning profiles." >&2
        exit 1
    fi
fi
python3 "$ROOT/scripts/configure-signing.py" "$DST/$BRAND_NAME.xcodeproj/project.pbxproj"

command -v go >/dev/null || {
    echo "go is not installed. The client's core is Go built as a c-archive;" >&2
    echo "see upstream/PangolinGo/go.mod for the required version." >&2
    exit 1
}
xcodebuild -version >/dev/null 2>&1 || {
    echo "xcodebuild is not usable. This needs full Xcode, not Command Line Tools:" >&2
    echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
    echo "The upstream Swift sources require Xcode 26.2 or newer." >&2
    exit 1
}

# ── Go core ───────────────────────────────────────────────────────────────────
# BUILDDIR must stay RELATIVE. Upstream computes GOROOT_ABS := $(CURDIR)/$(GOROOT),
# so an absolute BUILDDIR produces build/src//abs/path/goroot and silently builds
# against the wrong toolchain. Pointing it outside build/src means the ~1GB
# patched-GOROOT rsync survives the next rebrand, which wipes build/src.
echo "go     building libpangolin (universal)"
# Clang otherwise defaults cgo objects to the build host's macOS version,
# which can be much newer than the app's declared deployment target.
MACOSX_DEPLOYMENT_TARGET="$(python3 - "$DST/$BRAND_NAME.xcodeproj/project.pbxproj" <<'PY'
import plistlib, subprocess, sys
project = plistlib.loads(subprocess.check_output(
    ["plutil", "-convert", "xml1", "-o", "-", sys.argv[1]]))
versions = {o.get("buildSettings", {}).get("MACOSX_DEPLOYMENT_TARGET")
            for o in project["objects"].values()}
versions.discard(None)
if len(versions) != 1:
    sys.exit("expected one macOS deployment target, found %s" % sorted(versions))
print(versions.pop())
PY
)"
export MACOSX_DEPLOYMENT_TARGET
# Include the target in cgo's cache key as well as in the compiler environment.
export CGO_CFLAGS="${CGO_CFLAGS:--O2 -g} -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET"
export CGO_LDFLAGS="${CGO_LDFLAGS:--O2 -g} -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET"
make -C "$DST" build-macos BUILDDIR=../../.cache/go

# ── App ───────────────────────────────────────────────────────────────────────
# An arm64 binary needs a signature. For an ad-hoc build, compile without Xcode
# signing and sign the finished bundles below. Xcode otherwise requires a
# provisioning profile for the restricted entitlements even with identity "-".
# Real signing stays in Xcode so it can embed and validate provisioning profiles.
#
# The system extension will NOT load like this: macOS validates the restricted
# com.apple.developer.* entitlements against a provisioning profile or the
# signing certificate, and ad-hoc has neither. The app launches and every branded
# surface is real; the tunnel is unreachable. See README.
SIGNING_ARGS=(CODE_SIGNING_ALLOWED=YES OTHER_CODE_SIGN_FLAGS=--timestamp CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO)
if [ "$ZTARC_CODE_SIGN_IDENTITY" = "-" ]; then
    SIGNING_ARGS=(CODE_SIGNING_ALLOWED=NO)
fi

DERIVED="$ROOT/build/dd"
echo "xcode  $BRAND_NAME.app (identity: $ZTARC_CODE_SIGN_IDENTITY)"
set -o pipefail
NSUnbufferedIO=YES xcodebuild \
    -project "$DST/$BRAND_NAME.xcodeproj" \
    -scheme "$BRAND_NAME" \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$DERIVED" \
    -clonedSourcePackagesDirPath "$ROOT/.cache/spm" \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="$ZTARC_CODE_SIGN_IDENTITY" \
    DEVELOPMENT_TEAM="$ZTARC_TEAM_ID" \
    ZTARC_APP_PROVISIONING_PROFILE="$ZTARC_APP_PROVISIONING_PROFILE" \
    ZTARC_EXTENSION_PROVISIONING_PROFILE="$ZTARC_EXTENSION_PROVISIONING_PROFILE" \
    ENABLE_HARDENED_RUNTIME="$ZTARC_HARDENED_RUNTIME" \
    "${SIGNING_ARGS[@]}" \
    "$ZTARC_BUILD_ACTION" 2>&1 | tee "$ROOT/build/xcodebuild.log"

APP="$DERIVED/Build/Products/Release/$BRAND_NAME.app"
[ -d "$APP" ] || { echo "xcodebuild reported success but produced no $BRAND_NAME.app" >&2; exit 1; }

# ditto, not cp -R: bundles carry extended attributes and symlink structure that
# cp does not reliably preserve.
rm -rf "$ROOT/build/$BRAND_NAME.app"
ditto "$APP" "$ROOT/build/$BRAND_NAME.app"

if [ "$ZTARC_CODE_SIGN_IDENTITY" = "-" ]; then
    APP="$ROOT/build/$BRAND_NAME.app"
    EXT="$APP/Contents/Library/SystemExtensions/$BRAND_EXT_BUNDLE_ID.systemextension"
    echo "sign   ad-hoc app and system extension (development only)"
    # Xcode strips framework headers when embedding it, invalidating the
    # distribution's outer resource seal. Its nested helpers retain signatures.
    codesign --force --sign - --timestamp=none "$APP/Contents/Frameworks/Sparkle.framework"
    codesign --force --sign - --timestamp=none \
        --entitlements "$DST/PacketTunnel/macOS/PacketTunnel.entitlements" "$EXT"
    # Expand the build variable Xcode normally expands in the Sparkle Mach names.
    sed 's|$(PRODUCT_BUNDLE_IDENTIFIER)|'"$BRAND_BUNDLE_ID"'|g' \
        "$DST/$BRAND_NAME/macOS/$BRAND_NAME.entitlements" > "$ROOT/build/app-entitlements.plist"
    codesign --force --sign - --timestamp=none \
        --entitlements "$ROOT/build/app-entitlements.plist" "$APP"
else
    APP="$ROOT/build/$BRAND_NAME.app"
    SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/Current"
    # Xcode signs the framework on embed but leaves Sparkle's bundled helpers
    # ad-hoc signed. Sign them inside out, keeping their existing entitlements.
    echo "sign   Sparkle helpers for notarization"
    for helper in Autoupdate Updater.app XPCServices/Downloader.xpc XPCServices/Installer.xpc; do
        codesign --force --sign "$ZTARC_CODE_SIGN_IDENTITY" --timestamp --options runtime \
            --preserve-metadata=identifier,entitlements "$SPARKLE/$helper"
    done
    codesign --force --sign "$ZTARC_CODE_SIGN_IDENTITY" --timestamp --options runtime \
        --preserve-metadata=identifier,entitlements "$SPARKLE"
    codesign --force --sign "$ZTARC_CODE_SIGN_IDENTITY" --timestamp \
        --preserve-metadata=identifier,entitlements,flags,requirements "$APP"
fi

codesign --verify --deep --strict "$ROOT/build/$BRAND_NAME.app"
if [ "$ZTARC_CODE_SIGN_IDENTITY" != "-" ]; then
    python3 "$ROOT/scripts/verify-signing.py" "$ROOT/build/$BRAND_NAME.app" "$ZTARC_TEAM_ID"
fi

echo "→ build/$BRAND_NAME.app  ($(lipo -archs "$ROOT/build/$BRAND_NAME.app/Contents/MacOS/$BRAND_NAME" 2>/dev/null || echo 'arch unknown'))"
