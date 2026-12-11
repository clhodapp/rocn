# SPDX-License-Identifier: MIT
"""check-device-chains.py <split> <device package prefix> <expected json>:
compares the device wheels that each device-<target> extra of the host
wheel in <split> requires with the expected chains, a JSON object of
target to the parts of the wheels' names after the prefix, and checks
that each of those wheels is in <split>."""
import glob
import json
import os
import re
import sys
import zipfile

split, prefix, expected_path = sys.argv[1:]
with open(expected_path) as f:
    expected = json.load(f)
wheel_prefix = prefix.replace("-", "_")
hosts = [p for p in glob.glob(os.path.join(split, "*.whl")) if not os.path.basename(p).startswith(wheel_prefix + "_")]
assert len(hosts) == 1, hosts
with zipfile.ZipFile(hosts[0]) as z:
    metadata = next(n for n in z.namelist() if n.endswith(".dist-info/METADATA"))
    lines = z.read(metadata).decode().splitlines()
pattern = re.compile(rf'Requires-Dist: {re.escape(prefix)}-([a-z0-9-]+) == .*; extra == "device-(gfx[0-9a-z]+)"')
actual = {}
for line in lines:
    m = pattern.match(line)
    if m:
        actual.setdefault(m.group(2), []).append(m.group(1).replace("-", "_"))
if actual != expected:
    for target in sorted(set(actual) | set(expected)):
        if actual.get(target) != expected.get(target):
            print(f"{target}: the host wheel's extra requires {actual.get(target)}, expected {expected.get(target)}")
    sys.exit("check-device-chains: the device wheels of the extras differ from the expected chains")
for key in sorted({k for chain in expected.values() for k in chain}):
    if not glob.glob(os.path.join(split, f"{wheel_prefix}_{key}-*.whl")):
        sys.exit(f"check-device-chains: no {wheel_prefix}_{key} wheel")
print(f"check-device-chains: {len(expected)} targets match")
