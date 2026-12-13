# SPDX-License-Identifier: MIT
#
# The outputs of flake.nix for Nix without the flakes feature, loaded with
# flake-compat, which fetches the inputs that flake.lock pins:
#
#   rocn = import (fetchTarball "https://github.com/clhodapp/rocn/archive/main.tar.gz");
#   pkgs = import rocn.inputs.nixpkgs { overlays = [ rocn.overlays.default ]; };
let
  lock = builtins.fromJSON (builtins.readFile ./flake.lock);
  flakeCompat = lock.nodes.${lock.nodes.root.inputs.flake-compat}.locked;
in
(import (fetchTarball {
  url = "https://github.com/${flakeCompat.owner}/${flakeCompat.repo}/archive/${flakeCompat.rev}.tar.gz";
  sha256 = flakeCompat.narHash;
}) { src = ./.; }).defaultNix
