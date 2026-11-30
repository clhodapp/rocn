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
| `gcc-prefix` | the glibc and GCC 13 files that TheRock's clang compiles and links against |
| `therock-cmake` | CMake 3.31.12, the version of TheRock's CI image |
| `therock-graph` | TheRock's sub-project graph, which `src/rocn-deps` reads |
| `therock-patchelf` | the patchelf of TheRock's CI image |
| `therock-python` | the Python environment of TheRock's build tools |
| `therock-source` | the TheRock source tree of a build stage, with ROCn's patches |
| `therock-toolchain` | the compilers, CMake, Rust and cmake-purifier setup that every build uses |
