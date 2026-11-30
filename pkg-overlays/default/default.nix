# SPDX-License-Identifier: MIT
#
# The default package overlay: the ROCn package set (pkgs/default.nix)
# as the scope `pkgs.rocn`. A consumer that lists this flake in
# `projects` holds it as `rocn/default`, which its package sets apply by
# default.
{ closure-lib, ... }:
{
  overlay = final: prev: {
    rocn = final.lib.makeScope final.newScope (
      self:
      import ../../pkgs {
        inherit (final) lib;
        inherit (self) callPackage;
        inherit (closure-lib) purifier;
        # The nixpkgs of GCC 13.3 (the nixpkgs-gcc13 input, a pinned
        # dependency of the library), for the compiler alone.
        gcc13-pkgs = import closure-lib.caisson.dependencies.nixpkgs-gcc13 {
          localSystem = final.stdenv.hostPlatform.system;
        };
        # The Rust release builds of the rust-overlay input, a pinned
        # dependency of the library.
        rust-bin = (final.extend (import closure-lib.caisson.dependencies.rust-overlay)).rust-bin;
      }
    );
  };
}
