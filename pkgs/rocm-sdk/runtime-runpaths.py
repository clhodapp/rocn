# SPDX-License-Identifier: MIT
"""runtime-runpaths.py <patchelf> <root>: in each ELF file under <root>,
puts before each run-path entry inside `_rocm_sdk_devel` the entries of
the same path inside `_rocm_sdk_core` and `_rocm_sdk_libraries` that
exist. autoPatchelf names the first directory where it finds a library.
For a file of the runtime packages that is often a directory of the devel
tree, which mirrors the directory of the runtime package at the same
path. With these entries, the files find their libraries in an install
without the devel package."""
import os
import subprocess
import sys

patchelf, root = sys.argv[1:]
DEVEL = "/_rocm_sdk_devel/"
changed = 0
for directory, _, files in os.walk(root):
    for name in files:
        path = os.path.join(directory, name)
        if os.path.islink(path):
            continue
        with open(path, "rb") as f:
            if f.read(4) != b"\x7fELF":
                continue
        result = subprocess.run([patchelf, "--print-rpath", path], capture_output=True, text=True, check=False)
        rpath = result.stdout.strip()
        if result.returncode != 0 or DEVEL not in rpath + "/":
            continue
        entries = rpath.split(":")
        new = []
        for entry in entries:
            if DEVEL in entry + "/":
                for package in ("_rocm_sdk_core", "_rocm_sdk_libraries"):
                    counterpart = (entry + "/").replace(DEVEL, f"/{package}/", 1).rstrip("/")
                    resolved = counterpart.replace("$ORIGIN", directory, 1)
                    if os.path.isdir(resolved) and counterpart not in entries and counterpart not in new:
                        new.append(counterpart)
            new.append(entry)
        if new != entries:
            subprocess.run([patchelf, "--set-rpath", ":".join(new), path], check=True)
            changed += 1
print(f"runtime-runpaths: {changed} files changed")
