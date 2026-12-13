# ROCn

ROCn is a Nix build of [TheRock](https://github.com/ROCm/TheRock), AMD's
build system for ROCm. It builds TheRock releases from the same sources
and with the same settings as upstream TheRock. A TheRock artifact
becomes a separate Nix package, built against the Nix packages of the
artifacts it depends on.

ROCn is largely built and tested via LLMs.

## Binary cache

ROCn's builds are published to a binary cache at
`https://nix-cache.clhodapp.dev`, signed with this key:

```
nix-cache.clhodapp.dev-1:XV9+Oon4syQ1T63EtZgjcF+FcAQkOLr78BuY88n9pDM=
```

The flake's `nixConfig` lists the cache, so Nix offers to use it when
you build from the flake. To use it from a NixOS configuration instead:

```nix
nix.settings = {
  extra-substituters = [ "https://nix-cache.clhodapp.dev" ];
  extra-trusted-public-keys = [
    "nix-cache.clhodapp.dev-1:XV9+Oon4syQ1T63EtZgjcF+FcAQkOLr78BuY88n9pDM="
  ];
};
```

The cache has the packages of the Packages section for the GPU families
listed there: the artifacts, `rocm`, `hipStdenv`, and the Python
packages of `pythonOverrides` for Python 3.12 to 3.14. `forFamilies`
assembles its packages for several families locally from those cached
packages.

## Overlays

The flake has two overlays. They add the attribute `pkgs.rocn`, with the
packages that the Packages section describes, and differ in the nixpkgs
those packages are built against.

- `overlays.default` builds the ROCn packages against the nixpkgs that
  ROCn pins (nixos-26.11), rather than the nixpkgs you apply the overlay
  to. These are the derivations of the flake's `packages` output, so the
  binary cache has them.
- `overlays.consumer-nixpkgs` builds the ROCn packages against the
  nixpkgs you apply it to. The cache lacks these builds, so they build
  from source, and a change to your nixpkgs rebuilds them.

## Packages

A TheRock artifact, as listed in TheRock's `BUILD_TOPOLOGY.toml`, is a
package. Artifacts with device code are built per GPU family, and so are
the artifacts that depend on them:

```zsh
nix build 'github:clhodapp/rocn#amd-llvm'       # shared by the families
nix build 'github:clhodapp/rocn#blas-gfx120X'   # built for gfx1200 and gfx1201
```

An artifact built per family is `<artifact>-<family>`. The families are
the GPU families of TheRock, which divide its GPU targets between them:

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

The output of a package is the directories of its artifact, laid out as
in the `build/artifacts` directory of a TheRock build.

A package that builds on ROCn uses the attributes of `rocn.<family>` for
its GPU family, or of `rocn.forFamilies [ ... ]` for several families
(`docs/development/consumer-interface.md`):

| Attribute | What it is |
|---|---|
| `rocn.<family>.rocm` | The family's artifacts and the artifacts shared by the families, merged into a ROCm prefix |
| `rocn.<family>.rocmWithPackages (rocmPkgs: [ rocmPkgs.blas ... ])` | The selected artifacts and those they depend on, merged into a ROCm prefix |
| `rocn.<family>.hipStdenv` | A stdenv that compiles HIP with TheRock's clang for the family's GPUs, with `rocn.<family>.rocm` in the build inputs |
| `rocn.<family>.hipStdenvWithPackages (rocmPkgs: [ rocmPkgs.blas ... ])` | The same stdenv with a ROCm tree of the selected artifacts in the build inputs, so that the programs it builds keep that smaller tree in their closure |
| `rocn.<family>.pythonOverrides` | A Python package-set overlay that adds the packages below under `rocn` |
| `rocn.pythonPolyfill` | A Python package-set overlay, applied after `pythonOverrides`, that binds nixpkgs' `torch`, `triton`, `torchvision`, `torchaudio`, `apex`, `jax` and `jaxlib` to the packages under `rocn` |

```nix
rocn.gfx120X.hipStdenv.mkDerivation { ... }
(python314.override { packageOverrides = rocn.gfx120X.pythonOverrides; }).withPackages (ps: [ ps.rocn.torch ])
```

`examples/simple` is a flake that runs a small language model with the
torch of `rocn.gfx120X.pythonOverrides`.

`pythonOverrides` leaves the other attributes of the package set
unchanged. Packages of nixpkgs that depend on `torch` or `jax`, such as
`transformers`, keep nixpkgs' builds of them unless
`rocn.pythonPolyfill` is applied too, which shadows those attributes:

```nix
python314.override {
  packageOverrides = lib.composeManyExtensions [
    rocn.gfx120X.pythonOverrides
    rocn.pythonPolyfill
  ];
}
```

The Python packages under `ps.rocn`, for Python 3.12 to 3.14, are built
for TheRock's GPU targets together, as TheRock's release builds them.
TheRock splits its packages of ROCm, torch, torchvision and apex into
host packages and per-target device packages, and the `pythonOverrides`
of `rocn.<family>` installs the device packages of the family's targets.
`rocm-sdk` is also built for Python 3.11. On a package set of another
Python, evaluating a package of `ps.rocn` stops with an error that lists
the Python versions ROCn builds it for.

| Package | What it is |
|---|---|
| `rocm-sdk` | TheRock's `rocm` sdist and the wheels of `rocm[libraries]`, installed with the `rocm-sdk-device-<target>` wheels of the family's targets. `rocm-sdk.optional-dependencies.devel` is the `rocm-sdk-devel` wheel of the `rocm[devel]` extra, for building HIP code from Python, such as with `torch.utils.cpp_extension` |
| `torch` and the packages below | The wheels of TheRock's `external-builds/pytorch`. `torch` and `torchvision` are installed with the `amd-torch-device-*` and `amd-torchvision-device-*` wheels of the family's targets |

TheRock builds three torch releases. Under `ps.rocn`, the packages of a
release carry it as a suffix: `torch_2_14` is torch 2.14,
`torchvision_2_14` the torchvision built against it, and so on. The
packages without a suffix, such as `torch` and `torchvision`, are the
torch 2.15 set.

| Package | torch 2.15: `torch`, `torch_2_15` | torch 2.14: `torch_2_14` | torch 2.13: `torch_2_13` |
|---|---|---|---|
| `torch` | 2.15.0 | 2.14.0 | 2.13.0 |
| `triton` | 3.9.0 | 3.9.0 | 3.9.0 |
| `torchvision` | 0.29.2 | 0.29.0 | 0.28.0 |
| `torchaudio` | 2.11.1 | 2.11.0.3 | 2.11.0.2 |
| `apex` | 1.15.0 | 1.14.0 | 1.13.0 |
| `uccl` (experimental, `pkgs/pytorch/README.md`) | 0.1.1 | 0.1.1 | 0.1.1 |

apex's compiled extensions are separate packages, which a Python
environment opts into through `apex.optional-dependencies.<module>`.
`apex.optional-dependencies.amp_C`, for example, has the multi-tensor
kernels of `FusedAdam`. apex compiles a missing extension on first use,
which needs `rocm-sdk.optional-dependencies.devel`, a C++ compiler and
ninja.

For Python 3.12 to 3.14, the overlay also has JAX 0.11.2:

| Package | What it is |
|---|---|
| `jax-rocm10-plugin`, `jax-rocm10-pjrt` | The wheels of TheRock's `external-builds/jax`, with GPU code for TheRock's targets |
| `jax`, `jaxlib` | JAX's wheels from PyPI |

```nix
(python313.override { packageOverrides = rocn.gfx120X.pythonOverrides; }).withPackages (ps: [ ps.rocn.jax ps.rocn.jax-rocm10-plugin ])
```

### Assembling packages for several GPU families

`forFamilies` takes a list of GPU families and returns an attribute set
with the same attributes as `rocn.<family>`, built for the GPUs of the
listed families. A machine with an RX 9070 and an RX 6800 would use
`gfx120X` and `gfx103X`:

```nix
let
  rocnForGfx120XAndGfx103X = rocn.forFamilies [ "gfx120X" "gfx103X" ];
in
(python314.override { packageOverrides = rocnForGfx120XAndGfx103X.pythonOverrides; }).withPackages (ps: [ ps.rocn.torch ])
```

In `rocnForGfx120XAndGfx103X`, `rocm` merges the gfx120X and gfx103X
artifacts, `hipStdenv` compiles for the gfx120X and gfx103X targets, and
the Python packages install the device packages for those targets. The
binary cache has the per-family artifacts and the multi-target Python
wheels that `rocnForGfx120XAndGfx103X` is assembled from, so a build of
its packages downloads those and assembles the merged trees and installs
locally.

`examples/multi-gpu` is a flake that uses `forFamilies` to run a small
language model with ROCn's torch on GPUs of the gfx115X and gfx120X
families.

### What the `hipStdenv` contains

With `overlays.default`, `rocn.<family>.hipStdenv` is the stdenv of
ROCn's pinned nixpkgs with TheRock's clang in place of the compiler. The
rest of what a build gets from the stdenv also comes from the pin: bash,
coreutils, make, patchelf, the compiler and linker wrappers, and glibc,
which builds link against and whose dynamic linker they use. The inputs
you add to a derivation come from the nixpkgs you take them from:

| Part | Comes from |
|---|---|
| The stdenv: shell, tools, wrappers, glibc | ROCn's nixpkgs pin (nixos-26.11) |
| clang and the LLVM tools | TheRock, built by ROCn |
| The C++ headers, startup files and libgcc | GCC 13.3, from ROCn's `nixpkgs-gcc13` input (nixos-24.11) |
| The `buildInputs` you list | The nixpkgs you take them from |

In `rocn.gfx120X.hipStdenv.mkDerivation { buildInputs = [ pkgs.zlib ];
}`, `zlib` comes from your `pkgs`. That works when your nixpkgs has the
glibc of nixos-26.11 or an older glibc. With a newer glibc, a library
from your nixpkgs can need glibc symbols that the pinned glibc lacks,
and the link or the program's start fails. To build against a single
nixpkgs, take the inputs from ROCn's pin (`rocn.inputs.nixpkgs`), whose
packages cache.nixos.org serves, or apply `overlays.consumer-nixpkgs`,
which builds ROCn from source on your nixpkgs.

`rocn.<family>.hipStdenvWithPackages` takes a function that selects
artifacts from `rocmPkgs`, as `rocmWithPackages` does. Its ROCm tree has
the selected artifacts, the artifacts they depend on, and the clang and
HIP artifacts that the stdenv compiles with. The tree has the `lib`,
`run` and `dev` components of those artifacts, and leaves out their
tests, documentation and debug information. A program built with
`hipStdenv` keeps the whole `rocn.<family>.rocm` tree in its closure,
since its run paths point into that tree.

`examples/hip` is a flake that builds a CMake project with a HIP kernel
and a rocBLAS call with `rocn.gfx120X.hipStdenvWithPackages (rocmPkgs: [
rocmPkgs.blas ])`. The closure of its program is 5.6 GiB, and 26.2 GiB
with `rocn.gfx120X.hipStdenv`.

## ROCn build details

- `sources/therock.json` pins TheRock and the submodules it builds from,
  nested submodules included, as git entries of the [nix-purifiers
  library](https://github.com/nix-purifiers/purifier).
- `locks/pip.json` locks TheRock's `requirements.txt` with
  [pip-purifier](https://github.com/nix-purifiers/pip-purifier), which
  builds the Python environment the TheRock build tools run in.
  `locks/pip-<project>-<cpXY>.json` locks the build requirements of a
  wheel of `external-builds`, from `sources/<project>`, for a Python
  version.
- `locks/cmake/<artifact>.json` records what building the artifact
  downloads, with
  [cmake-purifier](https://github.com/nix-purifiers/cmake-purifier),
  which builds the artifact in the sandbox and replays those downloads.
- `sources/artifact-deps.json` lists the artifacts that an artifact
  builds against, from the sub-project graph of a full configure of
  TheRock (`src/rocn-deps`). An artifact of a later stage also gets the
  artifacts of earlier stages that TheRock's CI hands its stage.
- `blas`, `sparse` and `solver` are interdependent: hipBLAS, in `blas`,
  links rocSOLVER, in `solver`, which builds on rocSPARSE and rocBLAS.
  They build together in a single tree, as in TheRock's CI, as the
  package `blas-sparse-solver-<family>`. The packages `blas-<family>`,
  `sparse-<family>` and `solver-<family>` link their artifact
  directories from that build. AMD's packages of the release also make
  `blas` and `solver` interdependent.
- A sub-project that runs pip in its configure, as rocBLAS does to
  install Tensile into a virtual environment, fetches from PyPI.
  pip-purifier's PyPI handler locks the files pip fetched, and the
  sandbox build serves them along with the index pages pip reads.
  cargo-purifier's crates.io handler does the same for the crates that
  cargo fetches, as in Mirage's build.

The sources are those that the TheRock release pins. The build tools are
those of TheRock's CI image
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

As TheRock does by default, the build compiles the system libraries that
ROCm uses (libdrm, numactl, elfutils and others) from the sources
TheRock specifies, into `lib/rocm_sysdeps`. The package version is the
version of the release, as TheRock's CI sets it.

## Notable differences from TheRock's build

- ROCn leaves out `wsl-rocdxg`, the ROCm driver for Linux under WSL on
  Windows. TheRock builds it on Windows, with the include files of
  Microsoft's Windows SDK.
- ROCn builds an artifact per Nix derivation. The artifacts it depends
  on are built by other derivations first. Before the configure,
  `pkgs/prebuilt.sh` copies their outputs into the build tree, the way
  TheRock's CI hands a build stage the artifacts of earlier stages.
- In a TheRock build, the target of an artifact also flattens it into
  `build/dist/rocm`, where later sub-projects find it through
  `ROCM_PATH`. ROCn builds artifacts separately, so `prebuilt.sh`
  flattens the dependencies there with TheRock's `fileset_tool.py`.
- TheRock builds a stage in a single tree. A dependency from the same
  stage therefore also brings the rest of that stage's directories, from
  the `stage` output that `pkgs/stage-rest.py` writes.
- A patch in `patches/<stage>/<artifact>/` changes the source of that
  artifact alone.
- TheRock's CI builds the Python bindings for CPython 3.10 to 3.14. ROCn
  builds them for 3.11 to 3.14, the versions that nixpkgs packages.
- TheRock's clang runs outside the Nix compiler wrapper. ROCn writes
  configuration files beside clang, under the target names that clang
  looks them up by. The files point clang to the glibc and the GCC 13
  headers of `pkgs/gcc-prefix`, along with the run paths of the nixpkgs
  libraries. The shared libstdc++ comes from nixpkgs. After the install,
  the run paths into the build directory are removed.
- Hardening is turned off in the nixpkgs compiler wrapper, so the
  compiles get the same flags as under TheRock's CI compiler.
- stdenv leaves the `config.guess` files of the sources in the form that
  TheRock's CI builds them with.
- CMake carries the nixpkgs patches that keep its searches inside the
  store.
- The `/usr` and `/opt` paths in the CMake files read `/var/empty`, as
  in other nixpkgs builds. The build's fallback paths for a ROCm or a
  library installed on the host therefore lead to an empty directory. In
  a merged ROCm tree such as the `rocm-hip` package
  (`pkgs/rocm-tree.nix`), the CMake fallbacks point to the tree itself.
  `hipcc` and `hipconfig` in that tree default `ROCM_PATH` to it.
- The `#!` lines of the installed scripts point to interpreters in the
  store, as in other nixpkgs packages.
- TheRock downloads the sources of `libcap` during the build. A script
  among them runs `/bin/bash`, a path outside the Nix build sandbox.
  `patches/compiler-runtime/libcap-script-bash.patch` points the libcap
  scripts to the bash that patches the sources.
- The packaging of the OpenCL runtime and the configure of RDC read
  `/etc/os-release`, a file outside the sandbox. Two patches make them
  read the file when it exists
  (`patches/compiler-runtime/core-ocl/opencl-packaging-os-release.patch`,
  `patches/dctools-core/rdc/rdc-os-release.patch`).
- rocprofiler-systems' test helper treats a build tree under the
  temporary directory as its extracted test package. Nix build trees sit
  under the temporary directory.
  `patches/profiler-apps/rocprofiler-systems/rocprofsys-tests-temp-dir.patch`
  makes the helper recognize the package by its directory name alone.

## License

MIT.
