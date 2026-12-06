# SPDX-License-Identifier: MIT
#
# The `default` package config: the `consumer-nixpkgs` overlay of ROCn,
# with the overlays it imports. ROCn's `default` overlay takes
# `pkgs.rocn` from this package config's sets, so these sets cannot
# apply it.
{ ... }:
{ lib, ... }:
{
  caisson.nixpkgs.overlays = [ lib.caisson.pkgOverlays.consumer-nixpkgs ];
}
