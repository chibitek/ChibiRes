#!/usr/bin/env python3
# check-signing.py | macOS Engineering | 2026-11-29
# Verify Developer ID release signatures and reject debugging access.
# Usage: python3 scripts/check-signing.py /path/ChibiRes.app
import pathlib
import plistlib
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
for path, identifier in [(app, 'com.chibitek.ChibiRes'),
                         (app / 'Contents/MacOS/ChibiResHelper', 'com.chibitek.ChibiRes.Helper')]:
    subprocess.run(['codesign', '--verify', '--strict', str(path)], check=True)
    result = subprocess.run(['codesign', '-d', '--entitlements', ':-', str(path)], capture_output=True, check=True)
    entitlements = plistlib.loads(result.stdout) if result.stdout.strip() else {}
    assert 'com.apple.security.get-task-allow' not in entitlements, 'Release contains debugging entitlement'
    requirement = ('=anchor apple generic and identifier "' + identifier + '" '
                   'and certificate leaf[subject.OU] = "DF9FB764AR" '
                   'and certificate leaf[field.1.2.840.113635.100.6.1.13] exists '
                   'and !(entitlement["com.apple.security.get-task-allow"] exists)')
    subprocess.run(['codesign', '--verify', '-R', requirement, str(path)], check=True)
subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
print('Developer ID app and helper signatures passed; debugging entitlement absent.')
