# SPDX-License-Identifier: MIT
"""rewrite-shebangs.py <prefix> <python> <build python>: in each file
under <prefix> whose shebang names a Python of the store, puts <python>
in its place, keeping the shebang's arguments. The artifacts' scripts,
such as rocprofv3 and amd-smi, name the Python environment of TheRock's
build tools (<build python>), which an install for <python> would
otherwise keep in its closure. Fails if a file still names
<build python>."""
import os
import re
import sys

prefix, python, build_python = sys.argv[1:]
shebang = re.compile(rb"^#!\s*/nix/store/[^ \n]*/bin/python[0-9.]*")
changed = 0
remaining = []
for directory, _, files in os.walk(prefix):
    for name in files:
        path = os.path.join(directory, name)
        if os.path.islink(path):
            continue
        with open(path, "rb") as f:
            data = f.read()
        if data.startswith(b"#!"):
            new = shebang.sub(b"#!" + python.encode(), data, count=1)
            if new != data:
                mode = os.stat(path).st_mode
                os.chmod(path, mode | 0o200)
                with open(path, "wb") as f:
                    f.write(new)
                os.chmod(path, mode)
                data = new
                changed += 1
        if build_python.encode() in data:
            remaining.append(os.path.relpath(path, prefix))
print(f"rewrite-shebangs: {changed} files changed")
if remaining:
    sys.exit("rewrite-shebangs: files that still name the build Python:\n  " + "\n  ".join(remaining[:50]))
