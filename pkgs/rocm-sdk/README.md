# rocm-sdk

TheRock's Python packages of ROCm (`rocm-python-wheels`) installed for one
Python of nixpkgs, as `pip install rocm[libraries,devel]` with every
device extra installs them: the `rocm` package, `rocm-sdk-core`,
`rocm-sdk-libraries`, `rocm-sdk-devel`, `rocm-profiler` and each
`rocm-sdk-device-<target>` wheel. `rocm-python-wheels.forPython` builds it
for a Python, and `python.withPackages` takes it as a module.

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
