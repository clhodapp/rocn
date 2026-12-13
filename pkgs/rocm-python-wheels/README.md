# rocm-python-wheels

TheRock's Python packages of ROCm: the `rocm` sdist and the
`rocm-sdk-core`, `rocm-sdk-libraries`, `rocm-sdk-devel`, `rocm-profiler`
and `rocm-sdk-device-<target>` wheels. PyTorch builds against them and
loads its ROCm libraries through them.

TheRock's `build_tools/build_python_packages.py` builds them from the
artifacts, as TheRock's release does: `pkgs/default.nix` builds them
from the generic artifacts and the artifacts of a list of families, as
TheRock names them. The `pythonOverrides` of `rocn.<family>` install the
build for every family (`multiArch.allWheels`), with the device packages
of their targets (`pkgs/rocm-sdk`). `forPython` installs a build with
every device package for a Python of nixpkgs, and `forPytorch` and
`forJax` build TheRock's `external-builds` wheels against that install.

`devel-copy-writable.patch` changes the writable copy of TheRock's build
tools that the packager runs from. With it, the packager gives the files
it copies into `rocm-sdk-devel` the owner-write bit, as it already does
for the runtime packages, since the Nix store holds the artifacts
read-only.
