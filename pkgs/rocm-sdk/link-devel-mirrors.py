# SPDX-License-Identifier: MIT
"""Replaces each file of the expanded devel tree that mirrors a file of the
libraries tree with a relative symbolic link to it.

rocm_sdk mirrors the libraries tree into the devel tree with hard links,
which the Nix store keeps as copies. A link keeps one copy, and
`Path.samefile`, with which rocm_sdk checks the mirror, follows it.

Usage: link-devel-mirrors.py <site-packages>
"""

import filecmp
import os
import sys
from pathlib import Path

site = Path(sys.argv[1])
libraries = site / "_rocm_sdk_libraries"
devel = site / "_rocm_sdk_devel"
linked = 0
for libs_file in libraries.rglob("*"):
    if libs_file.is_symlink() or not libs_file.is_file():
        continue
    rel = libs_file.relative_to(libraries)
    if rel.parts[0] == ".devel_links" or "__pycache__" in rel.parts or rel == Path("__init__.py"):
        continue
    devel_file = devel / rel
    if devel_file.is_symlink() or not devel_file.is_file():
        continue
    if not filecmp.cmp(libs_file, devel_file, shallow=False):
        continue
    devel_file.unlink()
    devel_file.symlink_to(os.path.relpath(libs_file, devel_file.parent))
    linked += 1
print(f"linked {linked} devel files to the libraries tree")
