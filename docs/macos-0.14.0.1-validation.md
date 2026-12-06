# macOS 0.14.0.1 validation

Validated locally on 21 November 2026. No release was published.

## Source and toolchain

- Previous base: `fosrl/apple`, `mac-0.11.1`.
- New base: [`mac-0.14.0`](https://github.com/fosrl/apple/releases/tag/mac-0.14.0),
  commit `f15ec64e5dfa9aa6d82040094c0a3aacaa3feac6` (latest macOS tag at validation).
- ZTARC version: `0.14.0.1`, build number `1`.
- Embedded Go dependencies: Newt `v1.19.0`, Olm `v1.10.2`, from upstream `go.mod`/`go.sum`.
- Go `1.26.0`, darwin/arm64. Official archive SHA256 was verified before use:
  `b1640525dfe68f066d56f200bef7bf4dce955a1a893bd061de6754c211431023`.
- Xcode `27.0`, build `27A266a`; macOS SDK `27.0`.
- Sparkle remains pinned to `2.8.1`; upstream's Go runtime sleep-clock patch applied successfully.

## Passed checks

- `make check`: patches apply against pristine upstream; branding, source offers,
  isolated identifiers, disabled updater, artwork and project integrity pass.
- `make version` / `make upstream-version`: `0.14.0.1` / `mac-0.14.0`.
- Xcode project listing: exactly `ZTARC` and `PacketTunnel`, both as targets and
  schemes. The iOS app, tunnel and Live Activity target/source group are removed.
- `scripts/build-app.sh`: Go archives and Release app compile for arm64 and
  x86_64. `main.olmVersionOverride=1.10.2` is passed to both Go builds.
- `lipo`: both the app executable and packet-tunnel executable are universal.
- Parsed app and extension Info.plists: version `0.14.0.1`, build `1`, identifiers
  `io.ztarc.ZTARC` and `io.ztarc.ZTARC.PacketTunnel`. No Sparkle feed/key remains.
- Parsed signatures: both bundles carry `group.io.ztarc.ZTARC`; no unexpanded
  Xcode variable remains in the app entitlements.
- `codesign --verify --deep --strict build/ZTARC.app`: passes after ad-hoc signing
  the embedded Sparkle framework, extension and app, in that order.
- `otool -l`: both Go archives' build-version records specify macOS `14.0`,
  matching the Xcode deployment target. The initial host-default `26.0` linker
  warnings are resolved.
- Negative audit checks: missing synchronized-group exclusion file, dangling
  mnemonic object ID containing `LA`, restored CLI installer reference and wrong
  source-offer URL each fail with the expected diagnostic. Staged files were
  restored byte-for-byte afterwards and the clean audit passed again.
- `scripts/build-dmg.sh`: image created, mounted and detached; the Applications
  shortcut remains a symlink. License and notice are included.
- Shell syntax checks and `git diff --check` pass. `upstream/` remains clean.

The packet-tunnel target emits an App Intents metadata-extraction warning because
it does not link AppIntents.framework; the app's App Intents compile successfully.

## Local artifact

`build/ztarc-0.14.0.1.dmg` (ad-hoc signed development build):

```text
9d8c48f7b7225b05ea87cd872548bdfd7a96b377694e928e86baa1a2bb1d269f  ztarc-0.14.0.1.dmg
```

Verify from `build/` with:

```sh
shasum -a 256 -c ztarc-0.14.0.1.dmg.sha256
```

## Pending signed-device acceptance

This is build/package validation. App launch, login and live VPN traffic have
not been tested for this candidate. The ad-hoc build cannot activate the system
extension. Developer ID signing, provisioning and notarization are still required
for a usable distribution, as documented in the README.

Before a production release, verify clean install and upgrade with retained
accounts/keychain/config, console login and session recovery, system-extension
approval, tunnel traffic/DNS, organization and exit-node selection, on-demand
activation, launch at login, sleep/wake and interface changes on signed hardware.
Retain the previous installer and verify rollback and traffic recovery. Keep
automatic updates disabled until a ZTARC feed and signing key are provisioned.
