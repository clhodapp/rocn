# ROCn

ROCn is a Nix build of [TheRock](https://github.com/ROCm/TheRock), AMD's
build system for ROCm. It builds each TheRock release with the same
sources and settings as upstream TheRock. Each TheRock artifact is a
separate Nix package, built against the Nix packages of the artifacts it
depends on.

ROCn is largely built and tested via LLMs.

## Binary cache

ROCn's builds are published to a binary cache at
`https://nix-cache.clhodapp.dev`, signed with this key:

```
nix-cache.clhodapp.dev-1:XV9+Oon4syQ1T63EtZgjcF+FcAQkOLr78BuY88n9pDM=
```

The flake's `nixConfig` names the cache, so Nix offers to use it when you
build from the flake. To use it from a NixOS configuration instead:

```nix
nix.settings = {
  extra-substituters = [ "https://nix-cache.clhodapp.dev" ];
  extra-trusted-public-keys = [
    "nix-cache.clhodapp.dev-1:XV9+Oon4syQ1T63EtZgjcF+FcAQkOLr78BuY88n9pDM="
  ];
};
```

The cache holds every package of the Packages section for each of the
fourteen GPU families: the artifacts, `rocm`, `hipStdenv` and the Python
packages of `pythonOverrides` for Python 3.12 to 3.14. A scope for several
families (`forFamilies`) builds only the trees and installs that combine
those packages.

## Overlays

The flake has two overlays. Each one adds the attribute `pkgs.rocn`,
which holds the packages that the Packages section describes. They
differ in the nixpkgs those packages are built against.

- `overlays.default` builds the ROCn packages against the nixpkgs that
  ROCn pins (nixos-26.11), not against the nixpkgs you apply the overlay
  to. Everything under `pkgs.rocn` comes from that pin. These are the same
  derivations as the flake's `packages` output, so the binary cache has
  them.
- `overlays.consumer-nixpkgs` builds the ROCn packages against the nixpkgs
  you apply it to. The cache does not have these builds, so they build
  from source, and every change to your nixpkgs rebuilds them.

## Packages

Each TheRock artifact (`BUILD_TOPOLOGY.toml` in TheRock) is a package. An
artifact that holds device code is built per GPU family, and so is every
artifact that depends on one:

```zsh
nix build 'github:clhodapp/rocn#amd-llvm'       # built once, for every family
nix build 'github:clhodapp/rocn#blas-gfx120X'   # built for gfx1200 and gfx1201
```

An artifact built per family is `<artifact>-<family>`. The families are the
fourteen of TheRock that cover each of its 31 GPU targets once:

| Family | GPUs |
|---|---|
| `gfx900` | Vega 10: Vega 56, Vega 64, MI25 |
| `gfx90c` | Renoir, Lucienne and Cezanne integrated GPUs |
| `gfx906` | Radeon VII, MI50 |
| `gfx908` | MI100 |
| `gfx90a` | MI210, MI250 |
| `gfx94X` | MI300A, MI300X |
| `gfx950` | MI350X, MI355X |
| `gfx101X` | RDNA 1: RX 5000 series |
| `gfx103X` | RDNA 2: RX 6000 series and integrated GPUs |
| `gfx110X` | RDNA 3: RX 7000 series, 780M |
| `gfx115X` | RDNA 3.5 integrated GPUs: Strix Point, Strix Halo, Krackan |
| `gfx117X` | gfx1170 and gfx1171 integrated GPUs |
| `gfx120X` | RDNA 4: RX 9060, RX 9070, Radeon AI PRO R9700 |
| `gfx125X` | MI450 |

The output of a package is the directories of its artifact, as the
`build/artifacts` directory of a TheRock build holds them.

A package that builds on ROCn takes the scope of its GPU family, or
`forFamilies [ ... ]` for several (`docs/development/consumer-interface.md`):

| Attribute | What it is |
|---|---|
| `rocn.<family>.rocm` | Every artifact of the family, merged into one ROCm prefix |
| `rocn.<family>.rocmWithPackages (rocmPkgs: [ rocmPkgs.blas ... ])` | The selected artifacts and those they depend on, merged into one ROCm prefix |
| `rocn.<family>.hipStdenv` | A stdenv that compiles HIP with TheRock's clang for the family's GPUs |
| `rocn.<family>.pythonOverrides` | A Python package-set overlay that adds the packages below as `rocn` |
| `rocn.pythonPolyfill` | A Python package-set overlay, applied after `pythonOverrides`, that binds nixpkgs' `torch`, `triton`, `torchvision`, `torchaudio`, `apex`, `jax` and `jaxlib` to the packages of `rocn` |

```nix
rocn.gfx120X.hipStdenv.mkDerivation { ... }
(python314.override { packageOverrides = rocn.gfx120X.pythonOverrides; }).withPackages (ps: [ ps.rocn.torch ])
```

`pythonOverrides` changes no other name of the package set. Packages of
nixpkgs that depend on `torch` or `jax`, such as `transformers`, keep
nixpkgs' builds of them unless `rocn.pythonPolyfill` is applied too,
which shadows those names:

```nix
python314.override {
  packageOverrides = lib.composeManyExtensions [
    rocn.gfx120X.pythonOverrides
    rocn.pythonPolyfill
  ];
}
```

The Python packages of `ps.rocn`, for Python 3.12 to 3.14, are built
once for every GPU target, as TheRock's release builds them. TheRock's
packages of ROCm, torch, torchvision and apex are split into host
packages and a device package for each target, and a scope installs the
device packages of its targets. A scope for several families has the
device packages of each.

| Package | What it is |
|---|---|
| `rocm-sdk` | TheRock's `rocm` sdist and the wheels of `rocm[libraries]`, installed with the `rocm-sdk-device-<target>` wheels of the scope's targets; `rocm-sdk.optional-dependencies.devel` is the `rocm-sdk-devel` wheel of the `rocm[devel]` extra, for building HIP code from Python, such as with `torch.utils.cpp_extension` |
| `torch` and the others below | the wheels of TheRock's `external-builds/pytorch`; `torch` and `torchvision` installed with the `amd-torch-device-*` and `amd-torchvision-device-*` wheels of the scope's targets |

TheRock builds three torch releases. The packages of each carry the
release as a suffix in `ps.rocn`: `torch_2_14` is torch 2.14, `torchvision_2_14` the
torchvision built against it, and so on. The packages without a suffix,
`torch`, `torchvision` and the others, are the torch 2.15 set.

| Package | torch 2.15: `torch`, `torch_2_15` | torch 2.14: `torch_2_14` | torch 2.13: `torch_2_13` |
|---|---|---|---|
| `torch` | 2.15.0 | 2.14.0 | 2.13.0 |
| `triton` | 3.9.0 | 3.9.0 | 3.9.0 |
| `torchvision` | 0.29.2 | 0.29.0 | 0.28.0 |
| `torchaudio` | 2.11.1 | 2.11.0.3 | 2.11.0.2 |
| `apex` | 1.15.0 | 1.14.0 | 1.13.0 |
| `uccl` (experimental, `pkgs/pytorch/README.md`) | 0.1.1 | 0.1.1 | 0.1.1 |

apex's extensions are compiled for every target and installed one by
one: `apex.optional-dependencies.<module>` holds the package of each,
such as `apex.optional-dependencies.amp_C` for the multi-tensor kernels
of `FusedAdam`. apex compiles an extension it does not find on first use,
which needs `rocm-sdk.optional-dependencies.devel`, a C++ compiler and
ninja.

For Python 3.12 to 3.14, the overlay also has JAX 0.11.2:

| Package | What it is |
|---|---|
| `jax-rocm10-plugin`, `jax-rocm10-pjrt` | the wheels of TheRock's `external-builds/jax`, with the GPU code of every target |
| `jax`, `jaxlib` | JAX's wheels from PyPI |

```nix
(python313.override { packageOverrides = rocn.gfx120X.pythonOverrides; }).withPackages (ps: [ ps.rocn.jax ps.rocn.jax-rocm10-plugin ])
```

### Packages for several GPU families at once

`forFamilies` assembles one scope whose packages cover several GPU
families, such as for a machine with GPUs of more than one family. It
has the same attributes as the scope of a single family:

```nix
let
  scope = rocn.forFamilies [ "gfx120X" "gfx103X" ];
in
(python314.override { packageOverrides = scope.pythonOverrides; }).withPackages (ps: [ ps.rocn.torch ])
```

Its `rocm` holds the artifacts of each family, its `hipStdenv` compiles
for the targets of each, and its Python packages install the device
packages of each family's targets. Every package it combines is built
once, for one family or for every target, and the binary cache has it.
A scope for several families therefore compiles nothing: it builds only
the trees and installs that put those packages together.

### What the `hipStdenv` contains

With `overlays.default`, `rocn.<family>.hipStdenv` is the stdenv of ROCn's
pinned nixpkgs with TheRock's clang in place of the compiler. Everything a
build gets from the stdenv comes from the pin, not only the ROCm parts:
bash, coreutils, make, patchelf, the compiler and linker wrappers, and
glibc, which builds link against and whose dynamic linker they use. The
inputs you add to a derivation come from wherever you take them:

| Part | Comes from |
|---|---|
| The stdenv: shell, tools, wrappers, glibc | ROCn's nixpkgs pin (nixos-26.11) |
| clang and the LLVM tools | TheRock, built by ROCn |
| The C++ headers, startup files and libgcc | GCC 13.3, from ROCn's `nixpkgs-gcc13` input (nixos-24.11) |
| The `buildInputs` you list | The nixpkgs you take them from |

In `rocn.gfx120X.hipStdenv.mkDerivation { buildInputs = [ pkgs.zlib ]; }`,
`zlib` comes from your `pkgs`. That works when your nixpkgs has the glibc
of nixos-26.11 or an older one. With a newer glibc, a library from your
nixpkgs can need glibc symbols that the pinned glibc lacks, and the link
or the program's start fails. To build on one nixpkgs throughout, take
the inputs from ROCn's pin (`rocn.inputs.nixpkgs`), whose packages
cache.nixos.org serves, or apply `overlays.consumer-nixpkgs`, which
builds ROCn from source on your nixpkgs.

## ROCn build details

- `sources/therock.json` pins TheRock and every submodule it builds from,
  nested ones included, as git entries of the
  [nix-purifiers library](https://github.com/nix-purifiers/purifier).
- `locks/pip.json` locks the `requirements.txt` of TheRock with
  [pip-purifier](https://github.com/nix-purifiers/pip-purifier), which
  builds the Python environment the TheRock build tools run in.
  `locks/pip-<project>-<cpXY>.json` locks the build requirements of each
  wheel of `external-builds`, from `sources/<project>`, for one Python.
- `locks/cmake/<artifact>.json` records what building the artifact
  downloads, with [cmake-purifier](https://github.com/nix-purifiers/cmake-purifier),
  which builds the artifact in the sandbox and replays those downloads.
- `sources/artifact-deps.json` holds the artifacts each artifact builds
  against, from the sub-project graph of a configure of all of TheRock
  (`src/rocn-deps`). An artifact of a later stage gets those of earlier
  stages that TheRock's CI hands its stage.
- `blas`, `sparse` and `solver` depend on each other: hipBLAS, in
  `blas`, links rocSOLVER, in `solver`, which builds on rocSPARSE and
  rocBLAS. They build together in one tree, as in TheRock's CI, as the
  package `blas-sparse-solver-<family>`; the packages `blas-<family>`,
  `sparse-<family>` and `solver-<family>` link their artifact
  directories of that build. AMD's packages of the release also make
  `blas` and `solver` depend on each other.
- A sub-project that runs pip in its configure, as rocBLAS installs
  Tensile into a virtual environment, fetches from PyPI; pip-purifier's
  PyPI handler locks the files pip fetched, and the sandbox build serves
  them and the index pages pip reads. cargo-purifier's crates.io handler
  does the same for the crates that cargo fetches, as Mirage's build
  does.

The sources are those of the TheRock release, as its pins name them. The
build tools are those of TheRock's CI image
(`dockerfiles/build_manylinux_x86_64.Dockerfile` in TheRock), in
`pkgs/therock-toolchain` and `pkgs/therock-python`:

| Tool | Version | From |
|---|---|---|
| GCC and gfortran | 13.3 | the nixos-24.11 branch of nixpkgs (the `nixpkgs-gcc13` input) |
| CMake | 3.31.12 | `pkgs/therock-cmake`, the CMake package of nixos-25.05, updated to that version |
| Python | 3.12 | nixpkgs |
| Python of the Python bindings | 3.11, 3.12, 3.13, 3.14 | nixpkgs |
| patchelf | commit `d0f70ee`, after 0.18.0 | `pkgs/therock-patchelf` |
| Rust | 1.95.0 | the Rust project's release builds, through the `rust-overlay` input |

As TheRock does by default, the build compiles the system libraries ROCm
uses (libdrm, numactl, elfutils and others) from the sources TheRock names,
into `lib/rocm_sysdeps`. The package version is that of the release, as
TheRock's CI sets it.

## Notable differences from TheRock's build

- ROCn does not build `wsl-rocdxg`, the ROCm driver for Linux under WSL
  on Windows. TheRock builds it on Windows, with the include files of
  Microsoft's Windows SDK.
- ROCn builds each artifact in a separate Nix derivation. The artifacts
  it depends on are built by other derivations first. Before the
  configure, `pkgs/prebuilt.sh` copies their outputs into the build
  tree, the way TheRock's CI hands each build stage the artifacts of
  earlier stages.
- In a TheRock build, the target of an artifact also flattens it into
  `build/dist/rocm`, where later sub-projects find it through
  `ROCM_PATH`. ROCn builds one artifact at a time, so `prebuilt.sh`
  flattens each dependency there with TheRock's `fileset_tool.py`.
- TheRock builds a whole stage in one tree. A dependency from the same
  stage therefore also brings the rest of that stage's directories, from
  the `stage` output that `pkgs/stage-rest.py` writes.
- A patch in `patches/<stage>/<artifact>/` changes the source of that
  artifact alone.
- TheRock's CI builds the Python bindings for CPython 3.10 to 3.14.
  ROCn builds them for 3.11 to 3.14, the versions that nixpkgs packages.
- TheRock's clang runs outside the Nix compiler wrapper. ROCn writes a
  configuration file beside clang for each target name that clang looks
  the file up by. The file names the glibc and the GCC 13 headers of
  `pkgs/gcc-prefix`, along with the run paths of the nixpkgs libraries.
  The shared libstdc++ comes from nixpkgs. After the install, the run
  paths into the build directory are removed.
- Hardening is turned off in the nixpkgs compiler wrapper. The compiles
  then get the same flags as under TheRock's CI compiler.
- stdenv leaves the `config.guess` files of the sources in the form that
  TheRock's CI builds them with.
- CMake carries the nixpkgs patches that keep its searches inside the
  store.
- The `/usr` and `/opt` paths in the CMake files read `/var/empty`, as
  in other nixpkgs builds. The build's fallback paths for a ROCm or a
  library installed on the host therefore lead to an empty directory.
  In a merged ROCm tree such as the `rocm-hip` package
  (`pkgs/rocm-tree.nix`), the CMake fallbacks name the tree itself.
  `hipcc` and `hipconfig` in that tree default `ROCM_PATH` to it.
- The `#!` lines of the installed scripts name interpreters in the
  store, like those of any nixpkgs package.
- TheRock downloads the sources of `libcap` during the build. One of
  their scripts names `/bin/bash`, a path outside the Nix build sandbox.
  `patches/compiler-runtime/libcap-script-bash.patch` points the libcap
  scripts at the bash that patches the sources.
- The packaging of the OpenCL runtime and the configure of RDC both read
  `/etc/os-release`, a file outside the sandbox. Two patches make each
  read it only where it exists
  (`patches/compiler-runtime/core-ocl/opencl-packaging-os-release.patch`,
  `patches/dctools-core/rdc/rdc-os-release.patch`).
- rocprofiler-systems' test helper treats a build tree under the
  temporary directory as its extracted test package. Every Nix build
  tree sits under the temporary directory.
  `patches/profiler-apps/rocprofiler-systems/rocprofsys-tests-temp-dir.patch`
  makes the helper recognize the package by its directory name alone.

## License

MIT.
