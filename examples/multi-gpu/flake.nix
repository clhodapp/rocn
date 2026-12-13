# SPDX-License-Identifier: MIT
{
  description = "Runs a small language model with ROCn's torch on GPUs of the gfx115X and gfx120X families";

  nixConfig = {
    extra-substituters = [ "https://nix-cache.clhodapp.dev" ];
    extra-trusted-public-keys = [
      "nix-cache.clhodapp.dev-1:XV9+Oon4syQ1T63EtZgjcF+FcAQkOLr78BuY88n9pDM="
    ];
  };

  inputs = {
    rocn.url = "github:clhodapp/rocn";
    # ROCn's nixpkgs pin, so that the packages taken from nixpkgs, such as
    # transformers, are the builds that cache.nixos.org has.
    nixpkgs.follows = "rocn/nixpkgs";
  };

  outputs =
    { nixpkgs, rocn, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ rocn.overlays.default ];
      };
      inherit (pkgs) lib;

      # The packages of ROCn for the GPUs of the gfx115X and gfx120X
      # families. Its Python packages install the device code of gfx1150,
      # gfx1151, gfx1152, gfx1153, gfx1200 and gfx1201.
      rocnForGfx115XAndGfx120X = pkgs.rocn.forFamilies [
        "gfx115X"
        "gfx120X"
      ];

      # A Python package set with ROCn's packages under `rocn`.
      python = pkgs.python314.override { packageOverrides = rocnForGfx115XAndGfx120X.pythonOverrides; };

      # ROCn's torch, and transformers from nixpkgs. transformers lists
      # torch as an optional dependency rather than a required one, so the
      # environment gets torch from ps.rocn.torch, and transformers imports
      # that torch when it runs.
      env = python.withPackages (ps: [
        ps.rocn.torch
        ps.transformers
      ]);

      # SmolLM2-135M-Instruct, at a fixed revision of its Hugging Face
      # repository.
      revision = "12fd25f77366fa6b3b4b768ec3050bf629380bac";
      model = pkgs.linkFarm "smollm2-135m-instruct" (
        lib.mapAttrsToList
          (name: hash: {
            inherit name;
            path = pkgs.fetchurl {
              url = "https://huggingface.co/HuggingFaceTB/SmolLM2-135M-Instruct/resolve/${revision}/${name}";
              inherit hash;
            };
          })
          {
            "config.json" = "sha256-jrdA6Lvkz/lep7RYjReiQy3rFugHW8WCj/e6m+lNmCo=";
            "generation_config.json" = "sha256-h7kW7aqrZrOJm50N0HUnJ9/2ZmaG2gUE2JrgpuBVoBM=";
            "model.safetensors" = "sha256-WvVxy/B05tIaA1KNIzB5LlMspgjySscKFD9rNploq4w=";
            "tokenizer.json" = "sha256-nKms3bZSWhlOyKx6h/JPu6cjKpoV/6GvDBIk/NiI5Hw=";
            "tokenizer_config.json" = "sha256-Tsd9RPYu/rONfgRKHbMY9qk5Q4QlMS36MzuDgtutmN8=";
            "special_tokens_map.json" = "sha256-K3N5866BNSkoGlxgK8WhHB1OCpkQeqpZf+k2wegTylI=";
            "vocab.json" = "sha256-grhAEuOt1NAdEroURCAm5JuMu66tH3ns89kZeE+C3Hk=";
            "merges.txt" = "sha256-C1Toqk5T1Tg+LkvGNaVrQ/lkf3sTgy1dns2PgtrE9RA=";
          }
      );
    in
    {
      packages.${system}.default = pkgs.writeShellApplication {
        name = "small-model";
        text = ''
          export HF_HUB_OFFLINE=1
          exec ${env}/bin/python ${./run.py} ${model} "$@"
        '';
      };

      # A shell with the Python environment, for running other scripts
      # against the same torch.
      devShells.${system}.default = pkgs.mkShell { packages = [ env ]; };
    };
}
