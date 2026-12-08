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

  # The package set for each host compiler of pkgs/compilers.nix:
  # `pkgs.rocn-gcc13_3` builds with GCC 13.3, and `pkgs.rocn-gcc16_2`
  # with GCC 16.2, which is experimental. `pkgs.rocn-gcc13` and
  # `pkgs.rocn-gcc16` are the sets of the newest release of each GCC that
  # ROCn builds with. `pkgs.rocn` is the upstream set, the one built with
  # the host compiler of TheRock's CI image, GCC 13.3.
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
      rocn-gcc13_3 = packageSet {
        name = "gcc13_3";
        gcc = gcc13-pkgs.gcc13;
        gfortran = gcc13-pkgs.gfortran13;
      };
      # The GCC 16 of the nixpkgs this overlay is applied to, which must be
      # a 16.2 release.
      rocn-gcc16_2 =
        final.lib.throwIfNot (final.lib.versions.majorMinor final.gcc16.version == "16.2")
          "rocn-gcc16_2 builds with GCC 16.2, and the gcc16 of this nixpkgs is ${final.gcc16.version}."
          (packageSet {
            name = "gcc16_2";
            gcc = final.gcc16;
            gfortran = final.gfortran16;
          });
      rocn-gcc13 = final.rocn-gcc13_3;
      rocn-gcc16 = final.rocn-gcc16_2;
      rocn = final.rocn-gcc13_3;
    };
}
