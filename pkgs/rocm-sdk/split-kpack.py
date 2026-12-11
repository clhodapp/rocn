# SPDX-License-Identifier: MIT
"""split-kpack.py <patchelf> <out> <kpackLibs>: moves to <kpackLibs>, at
the same relative paths, the files of <out> that a tree of the install
(tree.py) has to hold as files rather than symlinks:

- the libraries that embed kpack search paths. HIP finds the archives of
  a library's GPU code at a path relative to the library's real file,
  which it reads from /proc/self/maps, so the library has to be a file
  in the tree that holds the archives of the tree's targets.
- the executables that load one of those libraries, directly or through
  other libraries of <out>. The kernel takes an executable's $ORIGIN
  from its real path, so an executable that is a symlink would load the
  libraries next to its target."""
import os
import struct
import subprocess
import sys

patchelf, out, kpack_out = sys.argv[1:]
PT_INTERP = 3


def is_executable(data):
    # An ELF file with a program interpreter.
    phoff, = struct.unpack_from("<Q", data, 32)
    phentsize, phnum = struct.unpack_from("<HH", data, 54)
    return any(struct.unpack_from("<I", data, phoff + i * phentsize)[0] == PT_INTERP for i in range(phnum))


elves = {}
for directory, _, files in os.walk(out):
    for name in files:
        path = os.path.join(directory, name)
        if os.path.islink(path):
            continue
        with open(path, "rb") as f:
            data = f.read()
        # ELF64 executables and shared objects (types 2 and 3) for x86-64
        # (machine 62); GPU code objects and object files are ELF too.
        if (
            data[:4] != b"\x7fELF"
            or data[4] != 2
            or struct.unpack_from("<H", data, 16)[0] not in (2, 3)
            or struct.unpack_from("<H", data, 18)[0] != 62
        ):
            continue
        needed = subprocess.run([patchelf, "--print-needed", path], capture_output=True, text=True, check=True).stdout.split()
        refs = b"kpack_search_paths" in data and not name.startswith("librocm_kpack")
        elves[path] = (name, needed, refs, is_executable(data))

kpack = {name for name, _, refs, _ in elves.values() if refs}
needs = {}
for name, needed, _, _ in elves.values():
    needs.setdefault(name, set()).update(needed)
loads = {}


def loads_kpack(name, seen=frozenset()):
    if name in kpack:
        return True
    if name in loads:
        return loads[name]
    if name in seen:
        return False
    result = any(loads_kpack(n, seen | {name}) for n in needs.get(name, ()))
    loads[name] = result
    return result


moved = sorted(
    path for path, (name, needed, refs, executable) in elves.items()
    if refs or (executable and any(loads_kpack(n) for n in needed))
)
for path in moved:
    destination = os.path.join(kpack_out, os.path.relpath(path, out))
    os.makedirs(os.path.dirname(destination), exist_ok=True)
    os.rename(path, destination)
    print(f"split-kpack: {os.path.relpath(path, out)}")
assert moved, "no file embeds kpack search paths"
