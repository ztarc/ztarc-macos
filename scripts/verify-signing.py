#!/usr/bin/env python3
"""Validate the Developer ID signature and profile on both macOS bundles."""

import datetime
import hashlib
import pathlib
import plistlib
import subprocess
import sys
import tempfile


def output(*args):
    return subprocess.check_output(args, stderr=subprocess.PIPE)


def verify(app, team):
    if not __debug__:
        raise RuntimeError("Signing verification requires Python without optimization")
    app = pathlib.Path(app)
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    app_id = info["CFBundleIdentifier"]
    extension_id = app_id + ".PacketTunnel"
    extension = app / "Contents/Library/SystemExtensions" / (extension_id + ".systemextension")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
    for bundle, bundle_id in [(app, app_id), (extension, extension_id)]:
        meta = subprocess.run(["codesign", "-dv", "--verbose=4", str(bundle)],
                              check=True, capture_output=True, text=True).stderr
        assert "Authority=Developer ID Application:" in meta, "not a Developer ID signature"
        assert "TeamIdentifier=" + team in meta, "wrong signing team"
        assert "Timestamp=" in meta, "missing secure timestamp"
        assert "(runtime)" in meta, "Hardened Runtime is disabled"
        signed = plistlib.loads(output("codesign", "-d", "--entitlements", ":-", str(bundle)))
        profile = plistlib.loads(output("security", "cms", "-D", "-i",
                                       str(bundle / "Contents/embedded.provisionprofile")))
        allowed = profile["Entitlements"]
        identifier = team + "." + bundle_id
        assert profile["TeamIdentifier"] == [team], "wrong profile team"
        assert profile["ProvisionsAllDevices"] is True, "not a Developer ID profile"
        assert profile["ExpirationDate"] > datetime.datetime.utcnow(), "expired profile"
        assert signed["com.apple.application-identifier"] == identifier, "wrong signed App ID"
        assert allowed["com.apple.application-identifier"] == identifier, "wrong profile App ID"
        assert signed["com.apple.developer.team-identifier"] == team
        assert not signed.get("com.apple.security.get-task-allow", False), "debug access is enabled"
        key = "com.apple.developer.networking.networkextension"
        assert signed[key] == ["packet-tunnel-provider-systemextension"]
        assert set(signed[key]) <= set(allowed[key]), "profile does not authorize packet tunnel"
        key = "com.apple.security.application-groups"
        assert signed[key] == ["group." + app_id]
        assert set(signed[key]) <= set(allowed[key]), "profile does not authorize App Group"
        if bundle == app:
            key = "com.apple.developer.system-extension.install"
            assert signed[key] is True and allowed[key] is True
        with tempfile.TemporaryDirectory() as directory:
            prefix = str(pathlib.Path(directory) / "certificate")
            output("codesign", "-d", "--extract-certificates=" + prefix, str(bundle))
            actual = hashlib.sha256(pathlib.Path(prefix + "0").read_bytes()).digest()
            assert actual in [hashlib.sha256(c).digest() for c in profile["DeveloperCertificates"]], \
                "profile does not contain the signing certificate"
        bundle_info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
        assert bundle_info["CFBundleIdentifier"] == bundle_id
        for key in ["CFBundleShortVersionString", "CFBundleVersion"]:
            assert bundle_info[key] == info[key], "app and extension versions differ"
        arches = output("lipo", "-archs", str(bundle / "Contents/MacOS" /
                        bundle_info["CFBundleExecutable"])).decode().split()
        assert set(arches) == {"arm64", "x86_64"}, "bundle is not universal"
        print("verified %s: profile %s (%s), team %s, timestamp, runtime, universal"
              % (bundle_id, profile["Name"], profile["UUID"], team))


if __name__ == "__main__":
    verify(sys.argv[1], sys.argv[2])
