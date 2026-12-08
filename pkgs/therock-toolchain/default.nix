# SPDX-License-Identifier: MIT
#
# The build tools of TheRock's CI image
# (dockerfiles/build_manylinux_x86_64.Dockerfile), as the arguments of
# build-artifact.nix: the host compiler with its gfortran, CMake 3.31.12
# (therock-cmake), the image's patchelf (therock-patchelf) and Rust
# 1.95.0. The image's host compiler is GCC 13.3, the release of
# gcc-toolset-13 on AlmaLinux 8; pkgs/default.nix takes the GCC as its
# `compiler` argument. The GCC gets the compiler wrapper of this nixpkgs, so it links against the same glibc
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
  runCommand,
  overrideCC,
  wrapCC,
  mkShell,
  cmake-purifier,
  pip-purifier,
  cargo-purifier,
  therock-cmake,
  therock-patchelf,
  # The unwrapped GCC and gfortran of pkgs/default.nix's `compiler`.
  gcc-cc,
  gfortran-cc,
  # Rust 1.95.0 (pkgs/default.nix).
  rust,
}:
let
  hostStdenv = overrideCC stdenv (wrapCC gcc-cc);
in
{
  stdenv = hostStdenv;
  gfortran = wrapCC gfortran-cc;
  cmake = therock-cmake;
  patchelf = therock-patchelf;
  # Rust without the compiler wrapper it propagates for linking, nixpkgs'
  # default GCC, which would come first on PATH and replace GCC 13.3 in
  # every build. rustc links with the cc on PATH, GCC 13.3 here, as
  # rustup's Rust links with the system compiler in TheRock's CI image.
  rust = runCommand "rust-${rust.version}" { } ''
    mkdir -p $out
    for entry in ${rust}/*; do
      if [ "$(basename "$entry")" != nix-support ]; then ln -s "$entry" $out/; fi
    done
  '';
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
