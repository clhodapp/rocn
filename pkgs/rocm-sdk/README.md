# rocm-sdk

TheRock's Python packages of ROCm (`rocm-python-wheels`) installed for
one Python of nixpkgs, as `pip install rocm[libraries,devel]` installs
them with the device extras of a set of GPU targets: the `rocm` package,
`rocm-sdk-core`, `rocm-sdk-libraries`, `rocm-sdk-devel`, `rocm-profiler`
and the `rocm-sdk-device-<target>` wheel of each target.
`python.withPackages` takes the install as a module.

`default.nix` installs the packages for a Python. With every device
wheel, it is the install that the multi-target builds of `pkgs/pytorch`
and `pkgs/jax` build against. With `hostOnly`, it installs the host
packages alone, for the trees below.

The install differs from a pip install in four ways, each because the
Nix store is read-only or because a Nix system has no system libraries:

- It expands the devel package's tarball, which `rocm_sdk` otherwise
  expands into `site-packages` on first use.
- `link-devel-mirrors.py` replaces each devel file that mirrors a
  libraries file with a relative symbolic link to it. `rocm_sdk` mirrors
  them with hard links, which the store keeps as copies.
- `read-only-devel.patch` makes `rocm_sdk` skip relinking the device
  files when the devel directory is read-only.
- autoPatchelf, run with TheRock's patchelf, adds a run path for each
  library a file needs that TheRock's CI image has installed: the
  nixpkgs libraries the artifacts link against, ROCn's OpenCL ICD loader
  for `clinfo`, and libpython for each `rocgdb-py<version>`.

## Installs for a set of targets

The `rocm-sdk` of `rocn.<family>.pythonOverrides` is a tree (`tree.nix`,
`tree.py`) of three kinds of packages, so that every piece is built once
and cached:

- The host install (`hostOnly`), one per Python. `relative-runpaths.py`
  makes its run paths into the install relative to `$ORIGIN`, which
  glibc takes from the path a library was opened by, so a library opened
  through a tree finds its dependencies in the tree. `split-kpack.py`
  moves to the `kpackLibs` output the libraries that embed kpack search
  paths, and the executables that load them.
- A device package for each target (`device.nix`), the files of its
  `rocm-sdk-device-<target>` wheel, which serves every Python.
- The tree symlinks to the files of the host install and of the device
  packages of its targets, adds the links for the devel tree that the
  `.devel_links` file of each device package lists, and copies the files
  of `kpackLibs`. HIP finds a library's device archives at a path
  relative to the library's real file, which it reads from
  `/proc/self/maps`, so those libraries are files of the tree. The tree
  does not refer to `kpackLibs`, which a garbage collection can delete
  once the tree is built.

`pkgs/python-overrides` builds the `torch` and `torchvision` of
`pythonOverrides` the same way, from TheRock's split of their wheels
(`pkgs/pytorch/kpack-split.nix`).
