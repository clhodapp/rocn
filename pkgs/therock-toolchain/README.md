# therock-toolchain

The build tools every artifact build takes, each version chosen to align
with upstream TheRock:

- GCC 13.3 and its gfortran, from the nixos-24.11 branch of nixpkgs,
  with the compiler wrapper of the current nixpkgs;
- CMake 3.31.12 (`therock-cmake`);
- patchelf, commit `d0f70ee` (`therock-patchelf`);
- Rust 1.95.0.

It also sets up cmake-purifier for these builds, with two handlers for
package managers that TheRock's sub-projects run during the build:
pip-purifier's PyPI handler, for rocBLAS's pip install, and
cargo-purifier's crates.io handler, for Mirage's cargo build.
