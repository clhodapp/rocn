# SPDX-License-Identifier: MIT
{

  description = "A Nix build of AMD's TheRock ROCm stack, kept current with TheRock releases";

  # Honored only when this flake is evaluated directly (`nix build`,
  # `nix flake check`) and the settings are accepted: answer the prompt,
  # or pass `--accept-flake-config` (a non-interactive run otherwise
  # ignores them with a warning). A consumer that takes this flake as an
  # input gets nothing from it and must declare the caches itself. The
  # clhodapp cache skips uploading paths its upstreams already hold.
  nixConfig = {
    extra-substituters = [
      "https://nix-cache.clhodapp.dev"
      "https://clhodapp.cachix.org"
      "https://nix-community.cachix.org"
      "https://numtide.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-cache.clhodapp.dev-1:XV9+Oon4syQ1T63EtZgjcF+FcAQkOLr78BuY88n9pDM="
      "clhodapp.cachix.org-1:EW/0conxH0OQyo0o4ub/grdkFspholmQMSnQyj0vrZI="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigGmycPPE="
    ];
  };

  inputs = {
    caisson.url = "github:nix-caisson/caisson";
    # fetchEntry, which fetches the git entries of sources/therock.json.
    purifier.url = "github:nix-purifiers/purifier";
    # buildCMakeProject, which builds each artifact from its lockfile in
    # locks/cmake/, and buildPipProject, which builds TheRock's Python
    # environment from locks/pip.json.
    cmake-purifier.url = "github:nix-purifiers/cmake-purifier";
    pip-purifier.url = "github:nix-purifiers/pip-purifier";
    # crates-io-handler, which locks and serves the crates that cargo
    # fetches inside an artifact's build, as Mirage's does.
    cargo-purifier.url = "github:nix-purifiers/cargo-purifier";
    # The nixpkgs of every build but its host compiler: the stable release,
    # which ROCn moves deliberately, as each move rebuilds every artifact.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # GCC 13.3, the release of gcc-toolset-13 in TheRock's CI image, which
    # the package set wraps as the host compiler (pkgs/therock-toolchain).
    nixpkgs-gcc13.url = "github:NixOS/nixpkgs/nixos-24.11";
    # Rust 1.95.0, the toolchain of TheRock's CI image, from the Rust
    # project's release builds (pkgs/therock-toolchain).
    rust-overlay.url = "github:oxalica/rust-overlay";
    # The library comes from the nixpkgs.lib mirror. The package sets
    # take nixpkgs.
    nixpkgs-lib.url = "github:nix-community/nixpkgs.lib";
    flake-parts.url = "github:hercules-ci/flake-parts";
    # Read by default.nix, which loads this flake's outputs for Nix
    # without the flakes feature.
    flake-compat = {
      url = "github:nix-community/flake-compat";
      flake = false;
    };
  };

  outputs =
    inputs@{
      caisson,
      purifier,
      cmake-purifier,
      pip-purifier,
      cargo-purifier,
      ...
    }:
    let
      lib = caisson.lib.caisson.mkLib {
        inherit (caisson.lib.caisson.pins.flake inputs) dependencies root;
        name = "rocn";
        systems = [ "x86_64-linux" ];
        projects = {
          inherit
            caisson
            purifier
            cmake-purifier
            pip-purifier
            cargo-purifier
            ;
        };

        configs = lib: lib.caisson.mkModules ./configs;

        pkgSets = lib: lib.caisson.nixpkgs.mkConfigurations { };

        libOverlays = lib: lib.caisson.mkLibOverlays ./lib-overlays;
        pkgOverlays = lib: lib.caisson.mkPkgOverlays ./pkg-overlays;
      };
    in
    lib.caisson.flake-parts.mkTopConfiguration { };

}
