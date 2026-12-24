"""Signs the iOS app with a given provisioning profile on CI (no Xcode account).

The Runner target is set to automatic signing, which works on a Mac signed in
to the team's Apple account and fails on CI ("No Accounts", "No profiles for
'app.balsm.health' were found"). This installs the profile and switches only
the Runner configurations (PRODUCT_BUNDLE_IDENTIFIER = app.balsm.health) to
manual signing with it and the Apple Distribution certificate; CocoaPods
targets are left alone, since a profile set for every target breaks them.
The certificate itself must already be in a keychain on the search list.

    python3 tool/ios_manual_signing.py <profile.mobileprovision>

Prints the profile's name (for the export options' provisioningProfiles).
Changes app/ios/Runner.xcodeproj/project.pbxproj in place: CI only, never
commit the result.
"""
import plistlib
import re
import shutil
import subprocess
import sys
from pathlib import Path

BUNDLE_ID = "app.balsm.health"
PBXPROJ = Path(__file__).resolve().parent.parent / "app/ios/Runner.xcodeproj/project.pbxproj"
PROFILE_DIRS = [
    Path.home() / "Library/MobileDevice/Provisioning Profiles",
    Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles",
]


def main(profile_path: str) -> None:
    decoded = subprocess.run(
        ["security", "cms", "-D", "-i", profile_path], check=True, capture_output=True
    ).stdout
    profile = plistlib.loads(decoded)
    name, uuid, team = profile["Name"], profile["UUID"], profile["TeamIdentifier"][0]

    for d in PROFILE_DIRS:
        d.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(profile_path, d / f"{uuid}.mobileprovision")

    text = PBXPROJ.read_text()
    block = re.compile(r"(isa = XCBuildConfiguration;.*?buildSettings = \{)(.*?)(\n\t\t\t\};)", re.S)
    runner = f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};"
    settings = {
        "CODE_SIGN_STYLE": "Manual",
        "CODE_SIGN_IDENTITY": '"Apple Distribution"',
        '"CODE_SIGN_IDENTITY[sdk=iphoneos*]"': '"Apple Distribution"',
        "DEVELOPMENT_TEAM": team,
        "PROVISIONING_PROFILE_SPECIFIER": f'"{name}"',
    }
    patched = 0

    def patch(m: re.Match) -> str:
        nonlocal patched
        body = m.group(2)
        if runner not in body:
            return m.group(0)
        for key, value in settings.items():
            line = f"\t\t\t\t{key} = {value};"
            pattern = re.compile(rf"^\t+{re.escape(key)} = .*?;$", re.M)
            body = pattern.sub(line, body) if pattern.search(body) else body + "\n" + line
        patched += 1
        return m.group(1) + body + m.group(3)

    PBXPROJ.write_text(block.sub(patch, text))
    if patched == 0:
        sys.exit(f"no Runner build configuration ({runner}) found in {PBXPROJ}")
    print(name)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
