# SPDX-License-Identifier: MIT
{ ... }:
{
  config,
  inputs,
  lib,
  ...
}:
{

  imports = [ inputs.flake-parts.flakeModules.partitions ];

  debug = false;
  caisson = {
    libOverlays.exported = libOverlays: {
      inherit (libOverlays) default;
    };
  };

  # The packages output: the derivations of the rocn scope. The scope
  # also holds a scope of consumer packages per GPU family and the
  # function forFamilies, which a packages output cannot hold.
  #
  # The check `locks` throws at evaluation time when an artifact's
  # lockfile is stale or missing, so `nix flake check --no-build` fails.
  # A stale or missing lockfile makes the artifact a placeholder that
  # fails only when built (pkgs/build-artifact.nix), and a move of the
  # nixpkgs pin stales every lockfile: the configure flags name the
  # store paths of the Pythons.
  perSystem =
    { pkgs, ... }:
    let
      packages = lib.filterAttrs (_: lib.isDerivation) pkgs.rocn;
      # The packages that own a lockfile: a slice of a set built together
      # carries the lock of the set's build, which is a package too.
      notLocked = lib.filterAttrs (
        name: drv: (drv.lockAttr or null) == name && drv.lockState != "locked"
      ) packages;
      showState =
        state:
        let
          names = builtins.attrNames (lib.filterAttrs (_: drv: drv.lockState == state) notLocked);
        in
        lib.optionalString (
          names != [ ]
        ) "\n${state} (${toString (builtins.length names)}): ${lib.concatStringsSep " " names}";
    in
    {
      inherit packages;
      checks.locks =
        if notLocked != { } then
          throw ''
            rocn: these artifacts' lockfiles are stale (locked with other configure flags) or missing:${showState "stale"}${showState "unlocked"}
            Relock them with src/rocn-lock, or keep the pin that moved their configure flags.''
        else
          pkgs.runCommand "rocn-locks" { } "echo pass > $out";
      caisson.checks.locks = {
        category = "eval";
        description = "every artifact's lockfile records the configure flags of its build";
      };
    };

  # The checks of rocn, with the pins of ./dependencies that only the
  # checks need. The caisson top gathers the checks of every
  # configuration declared inside it into its `checks` output. This
  # selector passes the configuration up to nothing, so a flake that
  # reads the exports of rocn evaluates neither the configuration nor
  # its pins.
  caisson.flake-parts.configurations.checks = lib.caisson.flake-parts.mkConfiguration {
    inherit (lib.caisson.pins.flake-compat ./dependencies) dependencies;
  };
  caisson.flake-parts.exported = _: { };

  partitionedAttrs.formatter = "formatter";

  partitions.formatter = {
    extraInputs = (lib.caisson.pins.flake-compat ./dependencies).dependencies;
    module =
      { inputs, ... }:
      {
        imports = [ inputs.treefmt-nix.flakeModule ];
        perSystem.treefmt.programs.nixfmt.enable = true;
      };
  };

}
