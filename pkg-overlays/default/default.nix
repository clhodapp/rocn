# SPDX-License-Identifier: MIT
#
# The default package overlay: the scope `pkgs.rocn` of ROCn's package
# set, which is built on ROCn's nixpkgs pin with the `consumer-nixpkgs`
# overlay. Its packages are those of the flake's `packages` output and
# of the binary cache, whatever package set the overlay is applied to.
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
