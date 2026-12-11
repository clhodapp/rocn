# SPDX-License-Identifier: MIT
"""tree.py <out> <host> <kpackLibs> <site-packages> <device>...: writes
<out>, TheRock's Python packages of ROCm for a set of GPU targets:

- a symlink to each file of the host install <host>, and a copy of each
  symlink in it;
- a copy of each file of <kpackLibs> (split-kpack.py), a reflink where
  the file system has them;
- a symlink to each file of each device package, under <site-packages>,
  and the links of its .devel_links file in the rocm-sdk-devel tree.

Fails when a symlink of <out> does not resolve, unless it did not
resolve in the package it was copied from."""
import filecmp
import json
import os
import subprocess
import sys

out, host, kpack_libs, site = sys.argv[1:5]
devices = sys.argv[5:]
# Symlinks that do not resolve in the package they are copied from, such
# as those of rocm-sdk-devel to the sanitizer runtimes of clang.
unresolved_in_source = set()


def link_tree(source, destination):
    for directory, dirs, files in os.walk(source):
        # The Nix metadata of the package, such as its propagated inputs,
        # which the tree's derivation writes for itself.
        if directory == source and "nix-support" in dirs:
            dirs.remove("nix-support")
        target_dir = os.path.join(destination, os.path.relpath(directory, source))
        os.makedirs(target_dir, exist_ok=True)
        for name in dirs + files:
            path = os.path.join(directory, name)
            target = os.path.join(target_dir, name)
            if os.path.islink(path):
                if os.path.lexists(target):
                    sys.exit(f"tree: {target} exists")
                os.symlink(os.readlink(path), target)
                if not os.path.exists(path):
                    unresolved_in_source.add(target)
            elif not os.path.isdir(path):
                if os.path.lexists(target):
                    # A device package ships some package files of the host
                    # install, such as _rocm_sdk_libraries/__init__.py.
                    if os.path.isfile(target) and filecmp.cmp(path, target, shallow=False):
                        continue
                    sys.exit(f"tree: {target} exists")
                os.symlink(path, target)


link_tree(host, out)
for directory, _, files in os.walk(kpack_libs):
    for name in files:
        path = os.path.join(directory, name)
        target = os.path.join(out, os.path.relpath(path, kpack_libs))
        os.makedirs(os.path.dirname(target), exist_ok=True)
        subprocess.run(["cp", "--reflink=auto", path, target], check=True)
for device in devices:
    link_tree(device, os.path.join(out, site))
    # The links that rocm_sdk adds to the expanded rocm-sdk-devel tree for
    # the files of a device package, as relative symlinks.
    links_dir = os.path.join(device, "_rocm_sdk_libraries", ".devel_links")
    for name in sorted(os.listdir(links_dir)) if os.path.isdir(links_dir) else []:
        with open(os.path.join(links_dir, name)) as f:
            for link in json.load(f)["links"]:
                path = os.path.join(out, site, "_rocm_sdk_devel", link["relpath"])
                if os.path.lexists(path):
                    sys.exit(f"tree: {path} exists")
                os.makedirs(os.path.dirname(path), exist_ok=True)
                os.symlink(link["target"], path)

dangling = []
for directory, dirs, files in os.walk(out):
    for name in dirs + files:
        path = os.path.join(directory, name)
        if os.path.islink(path) and not os.path.exists(path) and path not in unresolved_in_source:
            dangling.append(os.path.relpath(path, out))
if dangling:
    sys.exit("tree: symlinks that do not resolve:\n  " + "\n  ".join(dangling[:50]))
