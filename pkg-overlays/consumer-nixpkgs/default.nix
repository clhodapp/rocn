# SPDX-License-Identifier: MIT
#
# The package overlay `consumer-nixpkgs`: the ROCn package set
# (pkgs/default.nix) as the scope `pkgs.rocn`, built on the package set
# the overlay is applied to. Its packages differ from those of the
# binary cache, and a change to that package set rebuilds every
# artifact. A consumer that lists ROCn in `projects` selects it as
# `rocn/consumer-nixpkgs`. ROCn's package set applies it, and the
# `default` overlay reads that package set.
{ closure-lib, ... }:
{
  # The purifier packages that the builds use: cmake-purifier,
  # pip-purifier and cargo-purifier's crates.io handler.
  imports = map (name: closure-lib.caisson.pkgOverlays.${name}) [
    "cargo-purifier/default"
    "cmake-purifier/default"
    "pip-purifier/default"
  ];

  # The scope `pkgs.rocn` builds with GCC 13.3, the host compiler of
  # TheRock's CI image. `pkgs.rocn.gcc16` is the same package set built
  # with GCC 16 (pkgs/compilers.nix), which is experimental.
  overlay =
    final: prev:
    let
      packageSet =
        compiler:
        final.lib.makeScope final.newScope (
          self:
          import ../../pkgs {
            inherit (final) lib;
            inherit (self) callPackage;
            inherit (closure-lib) purifier;
            inherit compiler;
            # The Rust release builds of the rust-overlay input, a pinned
            # dependency of the library.
            rust-bin = (final.extend (import closure-lib.caisson.dependencies.rust-overlay)).rust-bin;
          }
        );
      # GCC 13.3 comes from the nixpkgs-gcc13 input, a pinned dependency
      # of the library, for the compiler alone.
      gcc13-pkgs = import closure-lib.caisson.dependencies.nixpkgs-gcc13 {
        localSystem = final.stdenv.hostPlatform.system;
      };
    in
    {
      rocn =
        packageSet {
          name = "gcc13";
          gcc = gcc13-pkgs.gcc13;
          gfortran = gcc13-pkgs.gfortran13;
        }
        // {
          gcc16 = packageSet {
            name = "gcc16";
            gcc = final.gcc16;
            gfortran = final.gfortran16;
          };
        };
    };
}
