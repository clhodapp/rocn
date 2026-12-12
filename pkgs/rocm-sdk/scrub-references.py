# SPDX-License-Identifier: MIT
"""scrub-references.py <patchelf> <remove-references-to> <root> <path>...:
removes the references to the store paths <path> from the files under
<root>. The files name them only as text, such as the include directories
of the compiler of their build in their debug information, which Nix's
reference scan counts as dependencies. Fails if a file names one in its
run path, which the dynamic loader reads."""
import os
import subprocess
import sys

patchelf, remove_references_to, root = sys.argv[1:4]
paths = sys.argv[4:]
hashes = [os.path.basename(p)[:32].encode() for p in paths]
scrubbed = 0
for directory, _, files in os.walk(root):
    for name in files:
        path = os.path.join(directory, name)
        if os.path.islink(path):
            continue
        with open(path, "rb") as f:
            data = f.read()
        named = [p for p, h in zip(paths, hashes) if h in data]
        if not named:
            continue
        if data[:4] == b"\x7fELF":
            rpath = subprocess.run([patchelf, "--print-rpath", path], capture_output=True, text=True, check=False).stdout
            for p in named:
                if p in rpath:
                    sys.exit(f"scrub-references: {path} names {p} in its run path")
        for p in named:
            subprocess.run([remove_references_to, "-t", p, path], check=True)
        scrubbed += 1
print(f"scrub-references: {scrubbed} files changed")
