# SPDX-License-Identifier: MIT
#
# The default package overlay. It sets `pkgs.rocn` to the `rocn` scope of
# ROCn's package set, which is ROCn's nixpkgs pin with the
# `consumer-nixpkgs` overlay applied. The packages in that scope are built
# against ROCn's pin, not against the package set this overlay is applied
# to, so they are the same derivations as the flake's `packages` output
# and the binary cache has them.
# A consumer that lists ROCn in `projects` holds it as `rocn/default`,
# which its package sets apply by default.
{ closure-lib, ... }:
{
  overlay =
    final: _prev:
    let
      system = final.stdenv.hostPlatform.system;
      sets = closure-lib.caisson.nixpkgs.pkgSets.default.children.nixpkgs;
    in
    {
      rocn =
        if sets ? ${system} then
          sets.${system}.value.rocn
        else
          throw "ROCn builds for ${builtins.concatStringsSep ", " (builtins.attrNames sets)}, not ${system}.";
    };
}
