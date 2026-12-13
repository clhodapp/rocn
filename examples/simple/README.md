# Running a small model with ROCn

This flake runs SmolLM2-135M-Instruct, a small chat model, with ROCn's
torch on GPUs of the gfx120X family: the RX 9060, RX 9070 and Radeon AI
PRO R9700.

```zsh
nix run 'github:clhodapp/rocn?dir=examples/simple'
nix run 'github:clhodapp/rocn?dir=examples/simple' -- 'Name three uses of a GPU.'
```

The script prints the GPU it runs on to standard error, then the model's
reply. On a machine with several GPUs, `ROCR_VISIBLE_DEVICES` selects
the GPUs that ROCm reports to torch.

## How the flake is put together

`flake.nix` takes ROCn as an input and follows ROCn's nixpkgs pin, so
the packages it takes from nixpkgs are the builds that cache.nixos.org
has. Its `nixConfig` lists ROCn's binary cache, which Nix offers to use
when you run the flake.

The flake applies `rocn.overlays.default` to nixpkgs and builds its
packages from these parts:

| Part | What it is |
|---|---|
| `python = pkgs.python314.override { packageOverrides = pkgs.rocn.gfx120X.pythonOverrides; }` | A Python package set with ROCn's packages for gfx120X under `rocn` |
| `python.withPackages (ps: [ ps.rocn.torch ps.transformers ])` | ROCn's torch, with nixpkgs' transformers. transformers lists torch as an optional dependency rather than a required one, so the environment gets torch from `ps.rocn.torch`, and transformers imports that torch when it runs |
| `model` | The model's files, downloaded with `fetchurl` from a fixed revision of its Hugging Face repository |
| `packages.default` | A script that runs `run.py` with the environment's Python and the model directory, with the Hugging Face client set to offline |

For a GPU of another family, replace `gfx120X` with its family from the
table in ROCn's README. For GPUs of several families in a machine,
`examples/multi-gpu` takes a scope from `forFamilies`.

`nix develop` opens a shell with the same Python environment, for
running other scripts against that torch.
