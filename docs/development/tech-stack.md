# Tech stack

- **caisson** composes the flake (`flake.nix`, `configs/`). The package
  overlay `pkg-overlays/consumer-nixpkgs` adds the attribute set
  `pkgs.rocn`, which `pkgs/default.nix` builds from
  `sources/therock.json` and `sources/BUILD_TOPOLOGY.toml` at evaluation
  time, on the package set the overlay is applied to. The package config
  `configs/nixpkgs/default` applies it on the nixpkgs pin. The package
  overlay `pkg-overlays/default` takes `pkgs.rocn` from that package
  config's sets (`closure-lib.caisson.nixpkgs.pkgSets.default`), so a
  consumer that applies it gets the packages of the binary cache.
- **The nix-purifiers library** (`purifier`) fetches the git entries of
  `sources/therock.json` (`fetchEntry`).
- **cmake-purifier** builds each artifact with `buildCMakeProject` from
  `locks/cmake/<attribute>.json`, which `cmake-purifier lock` writes
  with `--pre-configure`, `--target` and `--no-install`.
- **pip-purifier** builds the Python environment of the TheRock
  `requirements.txt` with `buildPipProject` from `locks/pip.json`.
- **nixpkgs** (nixos-26.11) supplies the toolchain, Python and the
  libraries of the build environment; the GCC 13.3 of the toolchain
  comes from nixos-24.11 (the `nixpkgs-gcc13` input).
- **Python** runs `src/rocn-update`, with `git` and `nix-prefetch-git`;
  **bash** runs `src/rocn-lock` and `pkgs/prebuilt.sh`.

## Files

| Path | What it holds |
|---|---|
| `sources/therock.json` | The TheRock tag and commit, and a git entry per source |
| `sources/BUILD_TOPOLOGY.toml` | The TheRock artifact graph at that commit |
| `sources/artifact-deps.json` | The artifacts each artifact builds against, from the sub-project graph of TheRock's configure (`src/rocn-deps`) |
| `sources/requirements.txt` | The TheRock Python requirements at that commit |
| `locks/pip.json` | The pip-purifier lock of those requirements |
| `sources/<project>/`, `locks/pip-<project>-<cpXY>.json` | The build requirements of each wheel of TheRock's `external-builds`, and their lock for one Python |
| `locks/cmake/<attribute>.json` | The cmake-purifier lock of each artifact |
| `patches/`, `patches/<stage>/` | Changes to the TheRock source, for every stage or for one |
| `configs/flake-parts/rocn/dependencies/` | The pins that only the checks and the formatter use |
| `pkgs/build-artifact.nix` | The build of one artifact, and its lock shell |
| `pkgs/therock-source/` | The source tree of one build stage |
| `pkgs/prebuilt.sh` | Fills a build tree with the artifacts it depends on |
