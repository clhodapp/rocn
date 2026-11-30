# SPDX-License-Identifier: MIT
#
# The build tools of TheRock's CI image
# (dockerfiles/build_manylinux_x86_64.Dockerfile), as the arguments of
# build-artifact.nix: GCC 13.3, the release of gcc-toolset-13 on AlmaLinux
# 8, as the host compiler, with its gfortran, CMake 3.31.12
# (therock-cmake), the image's patchelf (therock-patchelf) and Rust
# 1.95.0. The GCC comes from the nixpkgs-gcc13 input and gets the
# compiler wrapper of this nixpkgs, so it links against the same glibc
# as the libraries it builds with. The lock run gets the same through
# mkShell, and the cmake-purifier scope builds and locks with them.
#
# The lock run applies pip-purifier's PyPI handler to what it records: a
# sub-project that runs pip in its configure, as rocBLAS installs Tensile
# into a virtual environment, fetches from PyPI, whose pages change
# whenever a project publishes a file. The handler locks the files pip
# fetched and writes the pages from them, and the sandbox build replays
# both. cargo-purifier's crates.io handler does the same for the crates
# and index files that cargo fetches, as in Mirage's build.
{
  stdenv,
  overrideCC,
  wrapCC,
  mkShell,
  cmake-purifier,
  pip-purifier,
  cargo-purifier,
  therock-cmake,
  therock-patchelf,
  # The unwrapped GCC and gfortran of the nixpkgs-gcc13 input.
  gcc13-cc,
  gfortran13-cc,
  # Rust 1.95.0 (pkgs/default.nix).
  rust,
}:
let
  hostStdenv = overrideCC stdenv (wrapCC gcc13-cc);
in
{
  stdenv = hostStdenv;
  gfortran = wrapCC gfortran13-cc;
  cmake = therock-cmake;
  patchelf = therock-patchelf;
  inherit rust;
  mkShell = mkShell.override { stdenv = hostStdenv; };
  cmake-purifier = cmake-purifier.overrideScope (
    _: _: {
      stdenv = hostStdenv;
      cmake = therock-cmake;
      httpHandlers = [
        pip-purifier.pypi-handler
        cargo-purifier.crates-io-handler
      ];
    }
  );
}
