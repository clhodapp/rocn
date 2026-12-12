# SPDX-License-Identifier: MIT
"""tree.py <mode> <out> <host> <kpackLibs> <site-packages> <libraries tree>
<device>...: writes <out>, an install of a host package for a set of GPU
targets:

- a symlink to each file of the host install <host>, and a copy of each
  symlink in it;
- a copy of each file of <kpackLibs> (split-kpack.py), a reflink where
  the file system has them;
- a symlink to each file of each device package, under <site-packages>.

<mode> is `all` for every file, `libraries` for the files of TheRock's
packages of ROCm without its devel package, or `devel` for the files of
the devel package alone: the top-level `_rocm_sdk_devel`, `rocm_sdk_devel`
and `rocm_sdk_devel-*.dist-info` entries of <site-packages>, and the links
that the `.devel_links` file of each device package lists for the devel
tree. In a devel install, a symlink that would point out of those entries
points into <libraries tree>, the libraries install of the same targets,
by its absolute path; the other modes take `-` for it.

Fails when a symlink of <out> does not resolve, unless it did not
resolve in the package it was copied from."""
import filecmp
import json
import os
import subprocess
import sys

mode, out, host, kpack_libs, site, libraries_tree = sys.argv[1:7]
devices = sys.argv[7:]
assert mode in ("all", "libraries", "devel"), mode
DEVEL_ENTRIES = ("_rocm_sdk_devel", "rocm_sdk_devel")
# Symlinks that do not resolve in the package they are copied from, such
# as those of rocm-sdk-devel to the sanitizer runtimes of clang.
unresolved_in_source = set()


def is_devel(rel):
    """Whether a path relative to a package root is a file of the devel
    package."""
    parts = rel.split(os.sep)
    site_parts = site.split("/")
    if parts[: len(site_parts)] != site_parts or len(parts) <= len(site_parts):
        return False
    top = parts[len(site_parts)]
    return top in DEVEL_ENTRIES or (top.startswith("rocm_sdk_devel-") and top.endswith(".dist-info"))


def wanted(rel):
    if mode == "all":
        return True
    return is_devel(rel) == (mode == "devel")


def link_tree(source, prefix=""):
    for directory, dirs, files in os.walk(source):
        rel_dir = os.path.relpath(directory, source)
        # The Nix metadata of the package, such as its propagated inputs,
        # which the tree's derivation writes for itself.
        if rel_dir == "." and "nix-support" in dirs:
            dirs.remove("nix-support")
        for name in dirs + files:
            path = os.path.join(directory, name)
            rel = os.path.normpath(os.path.join(prefix, rel_dir, name))
            if os.path.isdir(path) and not os.path.islink(path):
                continue
            if not wanted(rel):
                continue
            target = os.path.join(out, rel)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            if os.path.islink(path):
                if os.path.lexists(target):
                    sys.exit(f"tree: {target} exists")
                os.symlink(os.readlink(path), target)
                if not os.path.exists(path):
                    unresolved_in_source.add(target)
            else:
                if os.path.lexists(target):
                    # A device package ships some package files of the host
                    # install, such as _rocm_sdk_libraries/__init__.py.
                    if os.path.isfile(target) and filecmp.cmp(path, target, shallow=False):
                        continue
                    sys.exit(f"tree: {target} exists")
                os.symlink(path, target)


link_tree(host)
for directory, _, files in os.walk(kpack_libs):
    for name in files:
        path = os.path.join(directory, name)
        rel = os.path.relpath(path, kpack_libs)
        if not wanted(rel):
            continue
        target = os.path.join(out, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        subprocess.run(["cp", "--reflink=auto", path, target], check=True)
for device in devices:
    if mode != "devel":
        link_tree(device, prefix=site)
    if mode == "libraries":
        continue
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

if mode == "devel":
    # Symlinks that point out of the devel entries point into the libraries
    # install, which holds the files of the other packages.
    site_root = os.path.join(out, site)
    for directory, dirs, files in os.walk(out):
        for name in dirs + files:
            path = os.path.join(directory, name)
            if not os.path.islink(path):
                continue
            target = os.readlink(path)
            if os.path.isabs(target):
                continue
            resolved = os.path.normpath(os.path.join(directory, target))
            rel = os.path.relpath(resolved, site_root)
            if rel.split(os.sep)[0] in DEVEL_ENTRIES or rel.startswith(".."):
                continue
            os.unlink(path)
            os.symlink(os.path.join(libraries_tree, site, rel), path)

dangling = []
for directory, dirs, files in os.walk(out):
    for name in dirs + files:
        path = os.path.join(directory, name)
        if os.path.islink(path) and not os.path.exists(path) and path not in unresolved_in_source:
            dangling.append(os.path.relpath(path, out))
if dangling:
    sys.exit("tree: symlinks that do not resolve:\n  " + "\n  ".join(dangling[:50]))
