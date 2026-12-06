# pkgs

The ROCn package set. `default.nix` reads `sources/therock.json` and
`sources/BUILD_TOPOLOGY.toml` and makes one package per TheRock artifact,
per GPU family where the artifact holds GPU code.

The files here build an artifact:

- `build-artifact.nix` builds one artifact, or a set that builds in one
  tree, with cmake-purifier from its lockfile in `locks/cmake/`.
- `prebuilt.sh` puts the artifacts a build depends on into the build
  directory before the configure, and marks them prebuilt for TheRock.
- `stage-rest.py` keeps the files of an artifact's stage directories that
  the artifact leaves out, for later artifacts of the same stage.
- `drop-build-rpaths.sh` removes run paths into the build directory from
  the installed files.
- `rocm-tree.nix` merges artifacts into one ROCm install, as the
  `rocm-hip` package does.

The directories hold the tools and sources the builds use:

| Directory | What it is |
|---|---|
| `gcc-prefix` | glibc and GCC 13 headers and libraries for TheRock's clang (version chosen to align with upstream TheRock) |
| `pytorch` | the wheels of TheRock's `external-builds/pytorch` for one Python: triton, torch, torchvision, torchaudio, apex and UCCL |
| `rocm-python-wheels` | TheRock's Python packages of ROCm, the `rocm` sdist and the `rocm-sdk-*` wheels, built from the artifacts |
| `rocm-sdk` | those packages installed for one Python of nixpkgs |
| `therock-cmake` | CMake 3.31.12 (version chosen to align with upstream TheRock) |
| `therock-graph` | TheRock's sub-project graph, which `src/rocn-deps` reads |
| `therock-patchelf` | patchelf, commit `d0f70ee` (version chosen to align with upstream TheRock) |
| `therock-python` | the Python environment of TheRock's build tools, on Python 3.12 (version chosen to align with upstream TheRock) |
| `therock-source` | the TheRock source tree of a build stage, with ROCn's patches |
| `therock-toolchain` | the compilers, CMake, Rust and cmake-purifier setup that every build uses (version chosen to align with upstream TheRock) |
