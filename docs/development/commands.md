# Commands

Every command runs from the repository root.

| Command | What it does |
|---|---|
| `nix build '.#<attribute>'` | Builds an artifact, such as `base` or `blas-gfx120X`. |
| `src/rocn-lock <attribute>...` | Writes `locks/cmake/<attribute>.json` for each artifact; lock the artifacts it depends on first. |
| `nix shell --inputs-from . 'nixpkgs#nix-prefetch-git' -c src/rocn-update` | Locks the sources of the newest TheRock release. |
| `src/rocn-deps` | Writes `sources/artifact-deps.json` from the configure of all of TheRock (`therock-graph`); run it after `rocn-update` with the new sources staged. |
| `(cd sources && nix run 'github:nix-purifiers/pip-purifier' -- lock --lockfile ../locks/pip.json)` | Relocks TheRock's Python requirements. |
| `nix flake check --no-build` | Evaluates every package and check. |
| `nix fmt` | Formats the Nix files. |
