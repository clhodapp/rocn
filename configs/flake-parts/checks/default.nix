# SPDX-License-Identifier: MIT
#
# The checks of ROCn: a flake-parts configuration declared inside the
# flake-parts caisson top (configs/flake-parts/rocn), whose dependencies
# are those of the caisson top with the pins of
# configs/flake-parts/rocn/dependencies beside them.
{ ... }:
{ inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem = {
    # Duplicated in the formatter partition of configs/flake-parts/rocn:
    # the partition and this configuration are separate evaluations.
    treefmt.programs.nixfmt.enable = true;

    caisson.checks.treefmt = {
      category = "format";
      description = "the Nix files are formatted with nixfmt";
    };
  };
}
