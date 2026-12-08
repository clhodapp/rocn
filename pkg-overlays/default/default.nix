# SPDX-License-Identifier: MIT
#
# The default package overlay. It sets `pkgs.rocn-gcc13_3`,
# `pkgs.rocn-gcc16_2`, `pkgs.rocn-gcc13`, `pkgs.rocn-gcc16` and `pkgs.rocn`
# to those scopes of ROCn's package set, which is ROCn's nixpkgs pin with
# the `consumer-nixpkgs` overlay applied. The packages in those scopes are
# built against ROCn's pin, not against the package set this overlay is
# applied to, so they are the same derivations as the flake's `packages`
# output and the binary cache has them.
# A consumer that lists ROCn in `projects` holds it as `rocn/default`,
# which its package sets apply by default.
{ closure-lib, ... }:
{
  overlay =
    final: _prev:
    let
      system = final.stdenv.hostPlatform.system;
      sets = closure-lib.caisson.nixpkgs.pkgSets.default.children.nixpkgs;
      scope =
        name:
        if sets ? ${system} then
          sets.${system}.value.${name}
        else
          throw "ROCn builds for ${builtins.concatStringsSep ", " (builtins.attrNames sets)}, not ${system}.";
    in
    {
      rocn-gcc13_3 = scope "rocn-gcc13_3";
      rocn-gcc16_2 = scope "rocn-gcc16_2";
      rocn-gcc13 = scope "rocn-gcc13";
      rocn-gcc16 = scope "rocn-gcc16";
      rocn = scope "rocn";
    };
}
