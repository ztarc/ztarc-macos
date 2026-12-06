# ZTARC for macOS

The ZTARC macOS client, built from the Pangolin Apple client without forking it.

[fosrl/apple](https://github.com/fosrl/apple) is pinned as a submodule under
`upstream/` and is **read, never written**. Branding is applied to a disposable
copy under `build/src`, and `scripts/audit-brand.sh` refuses to build anything
that still calls itself by the upstream name.

That constraint is the whole design. Because we never edit `upstream/`,
`git -C upstream status` stays clean and moving to a new upstream release is a
checkout rather than a merge against our own changes.

```
upstream/ ──stage──▶ build/src ──▶ audit ──▶ make ──▶ xcodebuild ──▶ hdiutil
            patches → strip-ios → sed → renames → overrides → assets
```

## Build

```sh
git submodule update --init
make build              # → build/ZTARC.app and build/ztarc-0.14.0.2.dmg
make check              # stage and audit only — no Xcode or Go needed
make version            # 0.14.0.2
make upstream-version   # mac-0.14.0
make icons              # regenerate brand/assets (rarely needed)
make clean
```

Needs **Xcode 26.2 or newer** and **Go 1.26 or newer**, as declared in
`upstream/PangolinGo/go.mod` (the upstream `.go-version` file is stale).
Command Line Tools alone are not enough;
`xcodebuild` will say so. `make check` deliberately needs neither, because most
changes here are to the rebranding rather than to the app.

The first build rsyncs and patches a private copy of GOROOT into `.cache/go`,
which takes a while and is then reused.

If Command Line Tools is your default, select Xcode just for the build:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer make build
```

## What works, and what does not

**The default local and CI test builds are ad-hoc signed.** Release builds
use Developer ID signing and Apple notarization on the release Mac.

That means **the tunnel does not work**. macOS validates the restricted
`com.apple.developer.*` entitlements against a provisioning profile or the
signing certificate, and ad-hoc has neither, so `OSSystemExtensionManager`
refuses to activate the packet tunnel and no VPN configuration can be created.
The app launches, the menu bar item appears, onboarding and preferences render,
and every branded surface is real. Connecting is not yet possible.

This is the one place the Windows client's "defer signing" posture does not
transfer: Gatekeeper is considerably less forgiving than SmartScreen. Treat this
pass as proof of the rebrand, not of the product.

Two consequences worth knowing so nobody chases them as bugs:

- Gatekeeper blocks a first double click on the downloaded app. Right-click →
  Open, or `xattr -dr com.apple.quarantine /Applications/ZTARC.app`.
- An ad-hoc signed app's keychain identity is derived from its code hash, which
  changes on every build, so saved credentials do not survive a rebuild. Expect
  to log in again each time.

Unblocking all of it needs, in order: an Apple Developer Program membership; an
approved Network Extension entitlement request; a registered
`group.io.ztarc.ZTARC` app group; a Developer ID Application certificate; and
ZTARC provisioning profiles. `scripts/build-app.sh` already reads the identity,
team and the app/extension profiles from the environment. See
[`docs/apple-signing.md`](docs/apple-signing.md) for the manual Apple account
steps and signed-build variables. Each target needs its own provisioning profile.

## How the rebranding works

Four layers, ordered most to least tolerant of upstream drift. **Use the least
fragile layer that can express the change.**

| Layer | Where | For |
|---|---|---|
| `brand/patches/*.patch` | applied first, against pristine upstream | structural edits — removing a SwiftUI section, deleting a view |
| `brand/rules.sed` | every text file in the staging tree | names, URLs, identifiers, log subsystems |
| `brand/overrides/` | whole files | `Info.plist`, entitlements — anything where what matters is what is *absent* |
| `brand/assets/` | artwork | app icon, menu bar icons, logo, accent colour |

Plus `scripts/strip-ios.py`, which removes the iOS app, tunnel and Live Activity targets from the Xcode
project structurally rather than as a patch, because a diff against a 1145-line
generated `project.pbxproj` would conflict on every upstream bump. It walks the
object graph and keeps what is reachable, so it stays correct when upstream
rearranges things. It writes the file back in OpenStep format — the format Xcode
itself writes — so there is never a question of whether the result is accepted.

`brand/brand.env` holds the names. `brand/rules.sed` spells them out literally so
the rules stay greppable; `scripts/audit-brand.sh` reads `brand.env` and asserts
the results, so the two cannot silently disagree.

### The audit is the point

**`scripts/audit-brand.sh` is what makes this safe.** A sed rule that stops
matching after an upstream bump fails silently: nothing errors, and a
ZTARC-named binary greets people under someone else's name.

Absence of the upstream name proves nothing on its own either. A substitution
that targets a *behaviour* rather than a name can stop matching without leaving
any forbidden word behind — the tree still compiles, still says ZTARC
everywhere, and quietly loses the change. So every such rule is paired with an
assertion that its result is present, in the file it was meant to land in.

**If you add a behavioural change, add its assertion in the same commit.**
ztarc-windows shipped a release with its patches silently unapplied before it
learned this; see its commit `e13e448`.

The forbidden-word scan has exactly three exemptions, each with its reason
written beside it in the script:

- `PangolinGo` / `libpangolin` — the Swift module and static library names for
  the Go core. Renaming them means rewriting `module.modulemap`, `OTHER_LDFLAGS`,
  upstream's `Makefile` and two `import` statements, for something no user sees.
- `github.com/fosrl/...` — the Go module path and the `newt` / `olm`
  dependencies. Dependencies, not branding.
- `LICENSE` and `NOTICE` — AGPL-3 *requires* retaining upstream's attribution.
  Naming the upstream project there is the compliance; removing it would be the
  violation.

The audit also checks the artwork exists and the accent colour is ours, because
every other check reads text and an image is bytes.

## What changed, and what deliberately did not

| | Upstream | ZTARC |
|---|---|---|
| App | `Pangolin.app` | `ZTARC.app` |
| Bundle ID | `net.pangolin.Pangolin` | `io.ztarc.ZTARC` |
| Extension | `…Pangolin.PacketTunnel` | `io.ztarc.ZTARC.PacketTunnel` |
| App group | `group.net.pangolin.Pangolin` | `group.io.ztarc.ZTARC` |
| URL scheme | `pangolin://` | `ztarc://` |
| VPN profile name | `Pangolin` | `ZTARC` |
| Support dir | `~/Library/Application Support/Pangolin` | `…/ZTARC` |
| Config | `pangolin.json` | `ztarc.json` |
| Add Account | Choose a hosted or self-hosted server | Starts device login at `https://console.ztarc.io` |
| Links | docs / terms / privacy | source code only |
| Auto-update | Sparkle, upstream's feed and key | disabled |
| Platforms | macOS + iOS | macOS |

The bundle identifier, app group and VPN profile name are **not cosmetic**.
Sharing them with an installed Pangolin client would put two products in one
container and one VPN configuration — the macOS analogue of the named-pipe
collision the Windows client's README warns about.

Deliberately unchanged: `PangolinGo`, `libpangolin`, `module.modulemap` and
`github.com/fosrl/newt` + `.../olm`. Internal names and dependencies, invisible
to users, and renaming them would be a large diff against a moving upstream for
no benefit.

## Rebasing on a new upstream

```sh
git -C upstream fetch --tags && git -C upstream checkout mac-<x.y.z>
# set UPSTREAM in brand/version.env, reset BUILD to 1
make check            # the patches and the audit will say what drifted
git add upstream brand/version.env && git commit
```

If a patch no longer applies, re-author it against the new upstream rather than
forcing it. If an assertion fails, the message names the file, what it was
looking for, and what breaks without it.

## Releasing

Run `make release-dmg` on the release Mac with the Developer ID identity and
both provisioning profiles configured. It builds, signs, and notarizes the DMG,
then verifies the installer and writes the final SHA-256 checksum. Publish the
verified DMG and checksum to a GitHub Release from the same commit.

GitHub Actions builds ad-hoc CI artifacts for pull requests and pushes to
`main`. Release credentials stay in the Mac's Keychain. The release version
comes from `brand/version.env`. Bump `BUILD` for a new release on the same
upstream version. See [local release steps](docs/apple-signing.md#publish-a-local-release).

## 0.14.0.1 upstream update

Pinned to [`mac-0.14.0`](https://github.com/fosrl/apple/releases/tag/mac-0.14.0),
commit `f15ec64e5dfa9aa6d82040094c0a3aacaa3feac6`. The embedded dependencies are
Newt 1.19.0 and Olm 1.10.2; upstream's Makefile passes Olm's own version to the
core separately from the app version.

The updated account and Settings UI, logs, exit-node handling, on-demand
activation, launch at login and App Intents follow upstream. The CLI install
shortcut and downloader are removed because ZTARC has no CLI distribution.
The companion socket uses the separate ZTARC account store and keychain.
Automatic updates remain disabled.

The ad-hoc build now compiles with Xcode signing disabled, then signs the
embedded framework, extension and app and verifies the bundle. The Go archive
uses the app's deployment target, including in cgo's cache key, so building on a
newer macOS does not silently raise the minimum supported OS.

Local universal app and DMG builds passed on 21 November 2026. See
[`docs/macos-0.14.0.1-validation.md`](docs/macos-0.14.0.1-validation.md) for the
checks, artifact checksum and pending signed-device acceptance. This update
does not resolve the signing and tunnel limitation described above.

## Known gaps

- **Ad-hoc builds cannot activate the tunnel.** Use a Developer ID build for
  device testing.
- **The wordmark is 240×60.** `brand/assets` generates the logo imageset from
  the same artwork the Windows client ships, which has no larger version. It
  will be soft on a Retina display. Regenerate from vector art when there is
  some — `scripts/make-icons.sh` is where.
- **The app icon is upscaled** from a 256×256 master for the same reason.
- **Two onboarding screenshots were removed** rather than replaced. They showed
  macOS dialogs with the upstream product's name rendered as pixels, which no
  substitution can reach and no text audit can see. Their instructions remain.
  Re-shooting them needs a signed build, because the dialogs only appear when
  the system extension actually loads.

## Licence

AGPL-3. This is a modified version of the Pangolin client for Apple devices,
Copyright (c) 2025 Fossorial, Inc. See `LICENSE` for the terms and `NOTICE` for
what was changed.
