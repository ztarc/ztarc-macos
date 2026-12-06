#!/usr/bin/env python3
"""Give each staged macOS target its own provisioning-profile setting."""

import pathlib
import runpy
import sys


def configure(path):
    pbx = runpy.run_path(str(pathlib.Path(__file__).with_name("strip-ios.py")))
    project = pbx["read_pbxproj"](path)
    objects = project["objects"]
    targets = {
        obj["name"]: obj for obj in objects.values()
        if obj.get("isa") == "PBXNativeTarget"
    }
    if set(targets) != {"ZTARC", "PacketTunnel"}:
        raise ValueError("expected exactly ZTARC and PacketTunnel signing targets")
    settings = {
        "ZTARC": "$(ZTARC_APP_PROVISIONING_PROFILE)",
        "PacketTunnel": "$(ZTARC_EXTENSION_PROVISIONING_PROFILE)",
    }
    for name, target in targets.items():
        configurations = objects[target["buildConfigurationList"]]["buildConfigurations"]
        for config_id in configurations:
            objects[config_id]["buildSettings"]["PROVISIONING_PROFILE_SPECIFIER"] = settings[name]
    pathlib.Path(path).write_text("// !$*UTF8*$!\n" + pbx["emit"](project) + "\n")


if __name__ == "__main__":
    configure(sys.argv[1])
