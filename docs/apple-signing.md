# Apple signing for device testing

The account is connected in Xcode to the PT Pistis Digital Indonesia team.
Certificate creation and Apple account authentication are completed manually by
the account owner. Developer ID signing, both provisioning profiles, and
notarization are verified. Live tunnel testing is pending.

## Validated on 4 December 2026

- Team: `PT Pistis Digital Indonesia`, `Q5RFT25JB8`.
- Identity: `Developer ID Application: PT Pistis Digital Indonesia (Q5RFT25JB8)`.
- Certificate SHA-1: `DBC7C7490D304F668671E6D0708B21C0F1EA7E26`.
- Certificate expiry: 3 January 2028, 06:55:35 UTC.
- The matching private key is present in the local login keychain. Installing the
  official Apple Developer ID G2 intermediate repaired the missing trust chain;
  no manual Always Trust override was added.
- App Group: `group.io.ztarc.ZTARC`, assigned to both registered App IDs.
- App profile: `ZTARC Developer ID`, UUID `e7ccd475-80df-4bcc-a39b-729ea36e47aa`.
- Extension profile: `ZTARC PacketTunnel Developer ID`, UUID
  `fe90f08d-8380-4cbb-98be-c18bcbcea510`.
- Both profiles authorize the selected certificate, explicit bundle identifiers,
  App Group and `packet-tunnel-provider-systemextension`. The app profile also
  authorizes system-extension installation.
- Both universal binaries pass `scripts/verify-signing.py`: trusted signatures,
  Apple timestamps, Hardened Runtime, no debugging entitlement, matching embedded
  profiles/certificates and matching app/extension versions.
- Xcode's injected base entitlements are disabled for signed builds because they
  added `com.apple.security.get-task-allow` to the initial build. Explicit secure
  timestamp flags are also required; the initial plain build disabled timestamps.
- The signed DMG is built at `build/ztarc-0.14.0.1.dmg`. Its companion
  `.sha256` file records the checksum of the current artifact.

Profiles and local signing files are kept outside Git. No private key was exported.

## Certificate

Creating a local Developer ID certificate requires the team's **Account Holder**.
The user's App Store Connect screenshot confirms that `abraham@pistis.id` is both
Account Holder and Admin for PT Pistis Digital Indonesia. Xcode displayed only
Admin and rejected creation with "This operation can only be performed by the
Account Holder" on 4 December 2026. The cause of this disagreement is unverified;
it does not establish that the user lacks the Account Holder role.

Use the Developer portal and a locally generated CSR as the next supported path:

1. On the build Mac, open Keychain Access → Certificate Assistant → Request a
   Certificate From a Certificate Authority.
2. Enter `abraham@pistis.id` as User Email Address, `ZTARC Developer ID` as Common
   Name, leave CA Email Address empty, and choose Saved to disk. Save the resulting
   `.certSigningRequest`. The private key remains in this Mac's keychain.
3. Sign in to the Apple Developer portal with that account and select PT Pistis
   Digital Indonesia. In Certificates, Identifiers & Profiles → Certificates → +,
   select Developer ID Application and follow the certificate-creation flow,
   uploading the CSR from this Mac.
4. Download the issued `.cer` and double-click it to install it in the local
   keychain. A certificate issued against a different private key will not provide
   a usable local signing identity.

The alternative Xcode flow, once the account-role issue is resolved, is:

In Xcode, open Settings → Apple Accounts → the developer account →
PT Pistis Digital Indonesia → Manage Certificates → + → Developer ID Application.
Wait until the new certificate appears, then click Done. Keep its private key in
the local keychain. Apple Distribution is for App Store distribution and does
not replace Developer ID Application for this build.

Record the Team ID from the developer account's Membership details. If Xcode
rejects certificate creation, resolve the displayed account/role issue before
continuing; do not revoke existing team certificates.

## Identifiers and provisioning

In the Apple Developer portal's Certificates, Identifiers & Profiles:

1. Register the App Group `group.io.ztarc.ZTARC`.
2. Register the explicit macOS App ID `io.ztarc.ZTARC`. Enable Network Extensions,
   System Extension, and membership in that App Group.
3. Register the explicit macOS App ID `io.ztarc.ZTARC.PacketTunnel`. Enable Network
   Extensions and membership in the same App Group.
4. Create two Developer ID provisioning profiles, one for each App ID, selecting
   the Developer ID Application certificate. Suggested names are
   `ZTARC Developer ID` and `ZTARC PacketTunnel Developer ID`.
5. Download/install both profiles. Xcode's team settings offer Download Manual
   Profiles. The profiles must authorize `packet-tunnel-provider-systemextension`
   and the App Group; the app profile must also authorize system-extension install.

The app and extension have distinct bundle IDs and cannot share one profile.
Apple's portal and Xcode must authorize the required capabilities before a signed
build can succeed.

## Build

Use the actual local certificate name or SHA-1 and actual installed profile names
or UUIDs below. Do not commit credentials or local profile files.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export ZTARC_CODE_SIGN_IDENTITY='DBC7C7490D304F668671E6D0708B21C0F1EA7E26'
export ZTARC_TEAM_ID='Q5RFT25JB8'
export ZTARC_APP_PROVISIONING_PROFILE='ZTARC Developer ID'
export ZTARC_EXTENSION_PROVISIONING_PROFILE='ZTARC PacketTunnel Developer ID'
make build
```

Signed builds enable Hardened Runtime by default. The build assigns profiles to
their respective targets in the disposable staged project; upstream is untouched.
`ZTARC_PROVISIONING_PROFILE` remains an alias for the app profile only. A missing
extension profile is an error, rather than using the app's profile for both targets.

The build automatically validates both signatures and embedded provisioning
profiles, including team, bundle ID, expiry, entitlements, and certificate match.
Notarize and staple the resulting test distribution before testing system-extension
activation under normal macOS protections. Live VPN testing is pending.

## Notarization authentication (manual)

The account owner completes credential creation and entry. No password is sent
through chat or written in the repository.

1. Sign in to https://account.apple.com with `abraham@pistis.id`.
2. Open Sign-In and Security → App-Specific Passwords → Generate an app-specific
   password. Use the label `ZTARC Notary` and complete Apple's authentication.
3. Open Terminal and run:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun notarytool store-credentials "ZTARC-Notary" --apple-id "abraham@pistis.id" --team-id "Q5RFT25JB8"
```

4. Paste the generated app-specific password at the password prompt and press
   Return. Input is hidden. Do not supply the normal Apple Account password.
5. Wait for `Credentials saved to Keychain`. Subsequent notarization commands use
   `--keychain-profile ZTARC-Notary`; they do not need the password in arguments.

After authentication, submit the signed DMG to Apple's notary service. Preserve
the submission ID so an interrupted wait can resume without uploading a duplicate.
Only an Accepted result followed by successful stapling and Gatekeeper assessment
establishes that notarization is complete. Recompute the DMG checksum after stapling.

The first notarization submission was rejected because four embedded Sparkle
helpers had ad-hoc signatures and lacked secure timestamps. Signed builds now
sign the helpers, framework, and enclosing app in that order. The rebuilt DMG
was accepted as `a5f2d569-04b2-45ad-aae3-cb02a3744c3c`. The stapled ticket
validated successfully. Gatekeeper accepted both the DMG and the app inside
it as Notarized Developer ID. The final DMG's SHA-256 is
`03516019afc90c6855a4777b21c97988b10745b31fe2b0d1b2a69edf8b6df4b4`.

Apple accepted the 0.14.0.2 direct-login build under submission
`060653c1-914b-486f-bd52-7a729461e482`. The stapled ticket, final checksum,
and Gatekeeper assessments of the DMG and its bundled app all passed.
The final DMG's SHA-256 is
`136351f27b9c6525e2eb63f54aafc9e8c7ff82739d5258945a5285200e7db6db`.

## Publish a local release

Commit the release source and version before building. Use the Developer ID
identity and profile variables in [Build](#build) with the local
`ZTARC-Notary` Keychain profile. Build the final installer on this Mac:

```sh
make release-dmg
```

This builds and signs the app, PacketTunnel and DMG, submits the signed disk image
to Apple, staples the ticket after acceptance, and verifies Gatekeeper for both
the DMG and the app inside it. The checksum covers the stapled disk image.
If interrupted after submission, run `make notarize` to resume using the same
DMG and submission ID. Set `ZTARC_NOTARY_PROFILE` for a different Keychain
profile.

After verification, use the version from the same commit and upload its
verified artifacts. Run from the repository root with GitHub CLI authenticated.

```sh
version="$(make -s version)"
tag="v$version"
dmg="ztarc-$version.dmg"
(cd build && shasum -a 256 -c "$dmg.sha256") &&
git diff --quiet HEAD &&
git tag -a "$tag" -m "ZTARC $version" HEAD &&
git push origin "refs/tags/$tag" &&
gh release create "$tag" --verify-tag --title "ZTARC $version" \
    --notes "Developer ID signed and Apple-notarized macOS installer." \
    "build/$dmg" "build/$dmg.sha256"
```

The tag identifies the exact source, including the pinned upstream submodule.
If release creation fails after the tag is pushed, retry the `gh release create`
command with the same tag and files. The Actions workflow builds ad-hoc CI
artifacts for pull requests and `main` without using signing credentials.

## References

- [Developer ID certificates: required Account Holder role](https://developer.apple.com/help/account/certificates/create-developer-id-certificates)
- [Create signing identities in Xcode](https://developer.apple.com/documentation/xcode/sharing-your-teams-signing-certificates)
- [Network Extensions entitlement and Developer ID profiles](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.networkextension)
- [Provisioned macOS App Groups](https://developer.apple.com/documentation/xcode/accessing-app-group-containers)
- [Create distribution-signed Mac code](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac)
