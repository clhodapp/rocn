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

## Overlays

The flake has two overlays. They add the attribute `pkgs.rocn`, with the
packages that the Packages section describes, and differ in the nixpkgs
those packages are built against.

- `overlays.default` builds the ROCn packages against the nixpkgs that
  ROCn pins (nixos-26.11), rather than the nixpkgs you apply the overlay
  to. These are the derivations of the flake's `packages` output, so the
  binary cache has them.
- `overlays.consumer-nixpkgs` builds the ROCn packages against the
  nixpkgs you apply it to, so their derivations follow that nixpkgs.
  Applied to the nixpkgs that ROCn pins, they are the derivations of the
  binary cache. Applied to another nixpkgs, they build from source, and
  a change to that nixpkgs rebuilds them.

### Without flakes

`default.nix` gives the flake's outputs to Nix without the flakes
feature. It loads them with
[flake-compat](https://github.com/nix-community/flake-compat), which
fetches the inputs that `flake.lock` pins, so the packages are the same
derivations that the binary cache has:

```nix
let
  rocn = import (fetchTarball "https://github.com/clhodapp/rocn/archive/main.tar.gz");
  pkgs = import <nixpkgs> { overlays = [ rocn.overlays.default ]; };
in
pkgs.rocn.gfx120X.rocm
```

Replace `main` with a commit to pin ROCn. Without a flake, Nix reads the
cache from your settings, such as the NixOS configuration in the Binary
cache section.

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
| `rocn.<family>.rocm` | The family's artifacts and the artifacts shared by the families, copied into a single ROCm prefix |
| `rocn.<family>.rocmWithPackages (rocmPkgs: [ rocmPkgs.blas ... ])` | The libraries, programs and development files of the selected artifacts and those they depend on, copied into a single ROCm prefix; `rocmPkgs.blas.test` and `rocmPkgs.blas.doc` add the tests and benchmarks, or the documentation, of an artifact |
| `rocn.<family>.hipStdenv` | A stdenv that compiles HIP with TheRock's clang for the family's GPUs, with `rocn.<family>.rocm` in the build inputs |
| `rocn.<family>.hipStdenvWithPackages (rocmPkgs: [ rocmPkgs.blas ... ])` | The same stdenv with a ROCm tree of the selected artifacts in the build inputs, so that the programs it builds keep that smaller tree in their closure |
| `rocn.<family>.python311` to `rocn.<family>.python314` | The Pythons of the nixpkgs that the ROCn packages are built against, with `pythonOverrides` as their `packageOverrides`: with `overlays.default`, the Pythons of ROCn's nixpkgs pin, whose packages under `rocn` the binary cache has |
| `rocn.<family>.pythonOverrides` | A Python package-set overlay that adds the packages below under `rocn` |
| `rocn.pythonPolyfill` | A Python package-set overlay, applied after `pythonOverrides`, that binds nixpkgs' `torch`, `triton`, `torchvision`, `torchaudio`, `apex`, `jax` and `jaxlib` to the packages under `rocn` |

```nix
rocn.gfx120X.hipStdenv.mkDerivation { ... }
rocn.gfx120X.python314.withPackages (ps: [ ps.rocn.torch ])
```

`examples/simple` is a flake that runs a small language model with
ROCn's torch for the gfx120X family.

### Python packages from the binary cache

`rocn.<family>.python314` and the other Pythons of `rocn.<family>` come
from the nixpkgs that the ROCn packages are built against, as the
overlays choose it. With `overlays.default` they are the Pythons of
ROCn's nixpkgs pin: the packages under `ps.rocn` in their package sets
are the derivations of the binary cache, and the rest of the set comes
from ROCn's nixpkgs pin, whose builds cache.nixos.org serves. A Python
environment built from them downloads torch, triton and the ROCm Python
packages:

```nix
rocn.gfx120X.python314.withPackages (ps: [ ps.rocn.torch ps.transformers ])
```

With `overlays.consumer-nixpkgs` they are the Pythons of your nixpkgs,
and the packages under `ps.rocn` build from source.

`pythonOverrides` leaves the other attributes of the package set
unchanged. A package of nixpkgs that lists `torch` as an optional
dependency, such as `transformers`, works with `ps.rocn.torch` in the
same environment, as in `examples/simple`. Packages of nixpkgs that
require `torch` or `jax`, such as `accelerate` and `flax`, keep nixpkgs'
builds of them unless `rocn.pythonPolyfill` is applied too, which
shadows those attributes. To add the polyfill or further packages to the
set, extend its `packageOverrides`. The added packages build against
ROCn's nixpkgs pin, and the packages under `ps.rocn` keep the
derivations of the cache:

```nix
let
  python = rocn.gfx120X.python314.override (old: {
    packageOverrides = lib.composeManyExtensions [
      old.packageOverrides
      rocn.pythonPolyfill
      (self: super: { my-package = self.callPackage ./my-package.nix { }; })
    ];
  });
in
python.withPackages (ps: [ ps.accelerate ps.my-package ])
```

`pythonOverrides` can also be the `packageOverrides` of a Python from
another nixpkgs, such as `pkgs.python314.override { packageOverrides =
rocn.gfx120X.pythonOverrides; }`. The packages under `ps.rocn` are then
built for that Python. A Python of another nixpkgs commit is a different
derivation, even in the same version, so those packages are derivations
that the cache lacks, and the build compiles torch, triton, torchvision
and the ROCm Python packages from source, which takes hours. The cache
serves them when the nixpkgs is ROCn's pin (`rocn.inputs.nixpkgs`).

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
rocn.gfx120X.python313.withPackages (ps: [ ps.rocn.jax ps.rocn.jax-rocm10-plugin ])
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
rocnForGfx120XAndGfx103X.python314.withPackages (ps: [ ps.rocn.torch ])
```

In `rocnForGfx120XAndGfx103X`, `rocm` has the gfx120X and gfx103X
artifacts, `hipStdenv` compiles for the gfx120X and gfx103X targets, and
the Python packages install the device packages for those targets. The
binary cache has the per-family artifacts and the multi-target Python
wheels that `rocnForGfx120XAndGfx103X` is assembled from, so a build of
its packages downloads those and assembles the ROCm trees and Python
installs locally.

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

`rocn.<family>.rocmWithPackages` takes a function that selects artifacts
from `rocmPkgs`. Its tree has the `lib`, `run` and `dev` components of
the selected artifacts and the artifacts they depend on: their
libraries, programs, headers, CMake files and compiler. An artifact's
`test` component holds its test programs, benchmarks and their data,
such as `rocblas-test` and `rocblas-bench`, and its `doc` component its
documentation; `rocmPkgs.blas.test` and `rocmPkgs.blas.doc` add them for
`blas`:

```nix
rocn.gfx120X.rocmWithPackages (rocmPkgs: [ rocmPkgs.blas rocmPkgs.blas.test ])
```

`rocn.<family>.rocm` has every component of every artifact of the
family.

`rocn.<family>.hipStdenvWithPackages` takes the same function. Its ROCm
tree is that of `rocmWithPackages`, with the clang and HIP artifacts
that the stdenv compiles with added to the selection. A program built
with `hipStdenv` keeps the whole `rocn.<family>.rocm` tree in its
closure, since its run paths point into that tree.

`examples/hip` is a flake that builds a CMake project with a HIP kernel
and a rocBLAS call with `rocn.gfx120X.hipStdenvWithPackages (rocmPkgs: [
rocmPkgs.blas ])`.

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

TheRock builds ROCm as a single CMake project made of many sub-projects.
Its CI splits the build into stages, such as the compiler, the runtime
and the math libraries. A stage packages the output of its sub-projects
as artifacts, directories of installed files split into components such
as `lib`, `dev` and `test`, and hands them to later stages. ROCn follows
the same structure with Nix derivations. Its build differs from
TheRock's in the ways below.

### What ROCn builds

- ROCn leaves out `wsl-rocdxg`, the ROCm driver for Linux running under
  WSL on Windows. TheRock builds that artifact on Windows, with headers
  from Microsoft's Windows SDK.
- TheRock's CI builds the Python bindings of ROCm for CPython 3.10 to
  3.14. ROCn builds them for 3.11 to 3.14, the versions of that range
  that nixos-26.11 has.

### How the artifacts are built

- ROCn builds an artifact per Nix derivation, where TheRock builds a
  stage in a single CMake build tree. Before configuring an artifact,
  `pkgs/prebuilt.sh` copies the artifacts it depends on into the build
  tree, as TheRock's CI does with the artifacts of earlier stages.
- In a TheRock build, sub-projects find the ROCm components built before
  them in `build/dist/rocm`, a single install prefix into which the
  files of the artifacts built so far are copied. `prebuilt.sh` creates
  that directory from the dependencies with `fileset_tool.py
  artifact-flatten`, the TheRock command that copies artifact files into
  a prefix.
- Within a stage, a TheRock sub-project can use files that an earlier
  sub-project of the stage left in the build tree, including files that
  the earlier sub-project's artifact leaves out. ROCn gives the
  derivation of an artifact a second output, `stage`, where
  `pkgs/stage-rest.py` writes those files, and passes it to the later
  artifacts of the stage.
- ROCn's patches are in `patches/<stage>/<artifact>/` and apply to the
  derivation of that artifact, so changing a patch rebuilds that
  artifact and the artifacts that depend on it.

### Compiler and flags

- TheRock's clang runs without the nixpkgs compiler wrapper, the script
  that passes the include and library paths of the Nix store to a
  compiler. ROCn writes clang configuration files beside clang, files of
  default flags that clang reads according to the target name it runs
  under. They give clang the glibc, the GCC 13 headers of
  `pkgs/gcc-prefix`, and run paths to the nixpkgs libraries. The shared
  libstdc++ comes from nixpkgs. After the install, run paths into the
  build directory are removed.
- ROCn turns off the hardening flags that the nixpkgs compiler wrapper
  adds, such as `-D_FORTIFY_SOURCE=3`. TheRock's CI compiles without
  them, and the flags change the code and the warnings of sub-projects
  that build with `-Werror`.
- nixpkgs' stdenv replaces the `config.guess` and `config.sub` scripts
  of a source with newer copies, which call x86-64 Linux
  `x86_64-pc-linux-gnu`. ROCn keeps the copies in the sources, so LLVM's
  host and default target stay `x86_64-unknown-linux-gnu`, as in
  TheRock's builds.

### Eliminating paths outside the Nix store

- ROCn's CMake has the nixpkgs patches that keep CMake's package
  searches inside the Nix store, away from `/usr` and `/opt`.
- As in other nixpkgs builds, the `/usr` and `/opt` paths in the
  installed CMake files are rewritten to `/var/empty`, so the fallbacks
  that look for a ROCm installed on the host find an empty directory. In
  a ROCm tree such as `rocn.<family>.rocm` (`pkgs/rocm-tree.nix`), those
  fallbacks point to the tree itself, and `hipcc` and `hipconfig`
  default `ROCM_PATH` to the tree.
- The `#!` lines of the installed scripts point to interpreters in the
  Nix store, as in other nixpkgs packages.

### Patches for the Nix build sandbox

The Nix build sandbox lacks `/bin/bash` and `/etc/os-release`, and its
build directories are under the temporary directory. These patches adapt
the build to it:

- TheRock downloads the sources of `libcap` during the build, and a
  libcap script starts with `#!/bin/bash`.
  `patches/compiler-runtime/libcap-script-bash.patch` points the libcap
  scripts to the bash of the build.
- The packaging of the OpenCL runtime and the configure of RDC, the ROCm
  Data Center tool, read `/etc/os-release`. Patches make them read the
  file when it exists
  (`patches/compiler-runtime/core-ocl/opencl-packaging-os-release.patch`,
  `patches/dctools-core/rdc/rdc-os-release.patch`).
- The test helper of rocprofiler-systems treats a copy of itself under
  the temporary directory as an extracted test package, and then looks
  for an installed rocprofiler-systems instead of the build tree.
  `patches/profiler-apps/rocprofiler-systems/rocprofsys-tests-temp-dir.patch`
  makes it check for the `rocprofsys-tests-*` directory that the test
  package extracts into.

## License

MIT.
