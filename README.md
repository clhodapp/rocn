# ROCn

ROCn builds AMD's ROCm stack with Nix, the way
[TheRock](https://github.com/ROCm/TheRock) builds it: the TheRock CMake
build, run one artifact at a time in the Nix sandbox, at the commits a
TheRock release pins.

## Packages

Each TheRock artifact (`BUILD_TOPOLOGY.toml` in TheRock) is a package.
An artifact that holds device code is built per GPU family, and so is
every artifact that depends on one:

```zsh
nix build 'github:clhodapp/rocn#amd-llvm'       # built once, for every family
nix build 'github:clhodapp/rocn#blas-gfx120X'   # built for gfx1200 and gfx1201
```

The families are `gfx110X` (gfx1100 to gfx1103), `gfx115X` (gfx1150 to
gfx1153) and `gfx120X` (gfx1200 and gfx1201). An artifact built per family
is `<artifact>-<family>`.

The output of a package is the directories of its artifact, as the
`build/artifacts` directory of a TheRock build holds them.

## How it builds

- `sources/therock.json` pins TheRock and every submodule it builds
  from, nested ones included, as git entries of the
  [nix-purifiers library](https://github.com/nix-purifiers/purifier).
- `python/pip-purifier.lock.json` locks the `requirements.txt` of
  TheRock with [pip-purifier](https://github.com/nix-purifiers/pip-purifier),
  which builds the Python environment the TheRock build tools run in.
- `locks/<artifact>.json` records what building the artifact downloads,
  with [cmake-purifier](https://github.com/nix-purifiers/cmake-purifier),
  which builds the artifact in the sandbox and replays those downloads.
- The libraries TheRock bundles (libdrm, numactl, elfutils and others)
  come from nixpkgs.

## Moving to a new TheRock release

From the repository root:

```zsh
nix shell --inputs-from . 'nixpkgs#nix-prefetch-git' -c src/rocn-update
(cd python && nix run 'github:nix-purifiers/pip-purifier' -- lock)
src/rocn-lock base amd-llvm …
```

`rocn-update` locks the sources of the newest release, `pip-purifier
lock` relocks the Python requirements, and `rocn-lock` relocks each
artifact after the artifacts it depends on.

## License

MIT.
