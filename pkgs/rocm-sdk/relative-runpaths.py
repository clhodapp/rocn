# SPDX-License-Identifier: MIT
"""relative-runpaths.py <patchelf> <root> <prefix>...: in each ELF file
under <root>, replaces each run-path entry that is inside one of the
prefixes with a path relative to $ORIGIN, as if the prefix were <root>,
and drops each absolute entry for a directory that does not exist.

A file opened through a symlink tree finds its libraries in that tree,
since glibc takes $ORIGIN from the path a library was opened by. The
prefixes are <root> itself, for a host install, or the site-packages of
a host install whose layout <root> shares, for a device package."""
import os
import subprocess
import sys

patchelf, root = sys.argv[1:3]
prefixes = sys.argv[3:]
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
        if result.returncode != 0:
            continue
        entries = []
        for entry in result.stdout.strip().split(":"):
            # An entry for a directory that does not exist, such as the
            # lib directory of the artifact a library was built in, which
            # the compiler wrapper of its build named.
            if entry.startswith("/") and not os.path.isdir(entry):
                continue
            for prefix in prefixes:
                if entry == prefix or entry.startswith(prefix + "/"):
                    target = os.path.join(root, os.path.relpath(entry, prefix))
                    relative = os.path.relpath(target, directory)
                    entry = "$ORIGIN" if relative == "." else f"$ORIGIN/{relative}"
                    break
            entries.append(entry)
        rpath = ":".join(entries)
        if rpath != result.stdout.strip():
            subprocess.run([patchelf, "--set-rpath", rpath, path], check=True)
            changed += 1
print(f"relative-runpaths: {changed} files changed")
