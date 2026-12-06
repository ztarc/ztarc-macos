#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$root/scripts/version.sh"
version="$(ztarc_version)"
dmg="ztarc-$version.dmg"
auth=(--keychain-profile "${ZTARC_NOTARY_PROFILE:-ZTARC-Notary}")

cd "$root/build"
codesign --verify --strict "$dmg"
# Require a Developer ID Application certificate before submitting anything.
codesign --verify -R='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$dmg"

if ! xcrun stapler validate "$dmg" >/dev/null 2>&1; then
    shasum -a 256 -c "$dmg.sha256"
    digest="$(shasum -a 256 "$dmg" | cut -d ' ' -f 1)"
    submission="notary-$version-$digest.json"
    if [ ! -s "$submission" ]; then
        xcrun notarytool submit "$dmg" "${auth[@]}" --output-format json > "$submission.tmp"
        mv "$submission.tmp" "$submission"
    fi
    id="$(plutil -extract id raw -o - "$submission")"
    echo "Apple notarization submission: $id"
    result="${submission%.json}-result.json"
    xcrun notarytool wait "$id" "${auth[@]}" --timeout 2h --output-format json > "$result"
    cat "$result"
    if [ "$(plutil -extract status raw -o - "$result")" != Accepted ]; then
        xcrun notarytool log "$id" "${auth[@]}" || true
        exit 1
    fi
    printf '%s  %s\n' "$digest" "$dmg" | shasum -a 256 -c -
    xcrun stapler staple "$dmg"
fi

xcrun stapler validate "$dmg"
codesign --verify --strict "$dmg"
spctl --assess --type open --context context:primary-signature --verbose=4 "$dmg"

mountpoint="$(mktemp -d "${TMPDIR:-/tmp}/ztarc-dmg.XXXXXX")"
trap 'hdiutil detach "$mountpoint" -quiet || true; rmdir "$mountpoint" || true' EXIT
hdiutil attach "$dmg" -mountpoint "$mountpoint" -nobrowse -readonly -quiet
codesign --verify --deep --strict "$mountpoint/ZTARC.app"
spctl --assess --type execute --verbose=4 "$mountpoint/ZTARC.app"

shasum -a 256 "$dmg" > "$dmg.sha256"
shasum -a 256 -c "$dmg.sha256"
