# Consumer interface

What a package built on ROCn uses: a ROCm tree, a stdenv that compiles
HIP, and Python packages. `familyScope` in `pkgs/default.nix` makes the
attribute set of these for a GPU family, from `pkgs/rocm-tree.nix`,
`pkgs/hip-stdenv` and `pkgs/python-overrides`.

## Shape

The attributes that depend on the GPU family are in an attribute set per
family, `pkgs.rocn.<family>`:

| Attribute | What it is |
|---|---|
| `pkgs.rocn.<family>.rocm` | Every artifact of the family and every artifact built once, merged into one ROCm prefix |
| `pkgs.rocn.<family>.hipStdenvWithPackages (rocmPkgs: [ ... ])` | The HIP stdenv over a ROCm tree of the selected artifacts |
| `pkgs.rocn.<family>.hipStdenv` | A stdenv whose compiler is TheRock's clang, wrapped, that compiles HIP for the family |
| `pkgs.rocn.<family>.python311` to `pkgs.rocn.<family>.python314` | The Pythons of the nixpkgs that the scope is built against, with `pythonOverrides` as their `packageOverrides`; with `overlays.default`, the Pythons of ROCn's nixpkgs pin, whose packages under `rocn` the binary cache has |
| `pkgs.rocn.<family>.pythonOverrides` | A Python package-set overlay that adds `rocn`, with `rocm-sdk`, `triton`, `torch`, `torchvision`, `torchaudio`, `apex`, `uccl` and JAX |
| `pkgs.rocn.forFamilies [ <family> ... ]` | An attribute set of the same shape for several families |
| `pkgs.rocn.pythonPolyfill` | A Python package-set overlay, applied after the `pythonOverrides` of `rocn.<family>` or `forFamilies`, that binds nixpkgs' names of those packages to the packages of `rocn` |

`<family>` is a family of the README's table, such as `gfx120X`. The
artifact packages (`blas-gfx120X` and the others) stay where they are.

A consumer package then reads:

```nix
{ rocn, cmake }:
rocn.gfx120X.hipStdenv.mkDerivation {
  # ...
  nativeBuildInputs = [ cmake ];
  buildInputs = [ rocn.gfx120X.rocm ];
}
```

and a Python environment:

```nix
pkgs.rocn.gfx120X.python314.withPackages (ps: [ ps.rocn.torch ps.rocn.torchvision ])
```

## The ROCm tree

`<family>.rocm` is `rocmTree` (`pkgs/rocm-tree.nix`) over every artifact
of the family and every artifact built once, the way `rocm-hip` merges
six of them. It has `bin/`, `include/`, `lib/` and `lib/llvm/`, as the
`dist/rocm` tree of a TheRock build does, and a setup hook that sets
`ROCM_PATH` and `HIP_PATH` to itself.

With `KPACK_SPLIT_ARTIFACTS`, an artifact keeps its host files in
`_generic` directories and its device code in `_<family>` directories.
The host files are the same for every family, so `forFamilies` merges
the host files once and the device code of each family.

`<family>.rocmWithPackages (rocmPkgs: [ rocmPkgs.blas ... ])` is the
same kind of tree over the artifacts that the function selects from
`rocmPkgs` and the artifacts they depend on (`closureOf` in
pkgs/default.nix), for a program that needs part of ROCm. It has the
`lib`, `run` and `dev` components of those artifacts (`components` in
`pkgs/rocm-tree.nix`). `rocmPkgs` has a field for each artifact, its
package; for an artifact built per family, that is the package of the
first family of the attribute set, and the tree takes the artifact of
every family. The field's `test` and `doc` attributes, such as
`rocmPkgs.blas.test`, select that component of the artifact as well
(`extraComponents` in `pkgs/rocm-tree.nix`). Selecting an artifact of a
set that builds together (`blas`, `sparse` and `solver`) brings the
whole set, since hipBLAS links rocSOLVER. The dependencies come from the
build graph, so the tree can hold artifacts that a program does not
load.

## The HIP stdenv

`<family>.hipStdenv` is nixpkgs' `overrideCC` of the stdenv with
TheRock's clang from `<family>.rocm`, wrapped by `wrapCCWith`. The
nixpkgs wrapper supplies what the clang configuration file of
`pkgs/prebuilt.sh` supplies to the artifact builds: the glibc headers,
the C++ headers, the dynamic linker and the run paths.

The C++ headers, startup files and libgcc are those of GCC 13.3
(`pkgs/gcc-prefix`), as for the artifacts; the shared libstdc++ at run
time is that of nixpkgs. The headers of nixpkgs' GCC 16 clash with HIP's
`__noinline__` in a plain C++ file that includes HIP headers, which
hipified projects have many of. The stdenv moves to nixpkgs' GCC once
builds of such projects pass with its headers; that move rebuilds no
artifact.

The stdenv also:

- puts `<family>.rocm` in the build inputs, so CMake finds `hip`,
  `rocblas` and the other packages by their config files;
- sets the default offload targets to the GPUs of the family
  (`--offload-arch` for each, and `GPU_TARGETS` and `AMDGPU_TARGETS` for
  CMake projects).

`<family>.hipStdenvWithPackages select` is the same stdenv over the tree
of `rocmWithPackages select` with `amd-llvm` and `core-hip` added to the
selection. A program's run paths point into the stdenv's tree, so the
program keeps that tree in its closure: `<family>.rocm` for `hipStdenv`,
and the smaller tree for `hipStdenvWithPackages`.

## The Python packages

`pythonOverrides` is a function `final: prev: { ... }` for
`python.override { packageOverrides = ...; }` or for nixpkgs'
`pythonPackagesExtensions`. It adds one attribute, `rocn`, merged with
the `rocn` of an earlier overlay, and changes no other name of the set.
`pythonPolyfill` (`pkgs/python-overrides/polyfill.nix`) is the overlay
that binds nixpkgs' `torch`, `triton`, `torchvision`, `torchaudio`,
`apex`, `jax` and `jaxlib` to the packages of `rocn`, so that the
packages of the set that depend on them build against ROCn's builds; a
set applies it only when it wants those names shadowed. The wheels are
built once for every GPU target and Python, as TheRock's release builds
them (`multiArch` in `pkgs/default.nix`). TheRock's packages of ROCm,
torch and torchvision are split into host packages and a device package
for each target, as TheRock's release publishes them, and the
`rocm-sdk`, `torch` and `torchvision` of `pythonOverrides` are trees
(`pkgs/rocm-sdk/tree.py`) of the host packages and the device packages
of the family's targets. HIP finds a library's device archives (kpack
files) relative to the library's real file, so a tree holds copies of
the libraries that refer to them and symlinks to everything else. apex
is split the same way. The `apex` of `pythonOverrides` is the host
install without its compiled extension modules, and each module is a
package in `apex.optional-dependencies.<module name>`: a copy of the
module with the archives of the family's targets next to it. The other
packages are `buildPythonPackage` with `format = "wheel"` over their
wheel. The packages:

- take their Python dependencies (numpy, filelock, sympy, networkx and
  the others of each wheel's metadata) from the package set they are
  added to;
- put `rocm-sdk` in `torch`'s dependencies, which reads the ROCm
  libraries through it. `rocm-sdk` is `rocm[libraries]`; the
  `rocm-sdk-devel` wheel of the `rocm[devel]` extra is in
  `rocm-sdk.optional-dependencies.devel`, a package of the devel files
  of the host install linked into the `rocm-sdk` of `pythonOverrides`,
  which `rocm_sdk` finds through the `rocm_sdk_devel` module;
- give `triton` a C compiler at run time, for the helper it compiles on
  first use;
- give `uccl` rdma-core's `libibverbs`, which it opens with `dlopen`.

Each torch release of TheRock is `torch_<major>_<minor>`: `torch_2_15`,
`torch_2_14` and `torch_2_13`, each with its triton and companions
(`torchvision_2_15` and the others). `torch` and the companions without
a suffix are `torch_2_15` and its companions.

The overlay also has `jax-rocm10-plugin` and `jax-rocm10-pjrt`, the
wheels of TheRock's `external-builds/jax`, with `jax` and `jaxlib` from
PyPI in the version those wheels build against.

`python311` to `python314` are the Pythons of `distPythons` in
`pkgs/default.nix`, taken from the scope's package set, with
`pythonOverrides` as their `packageOverrides`. The scope's package set
is ROCn's nixpkgs pin with `overlays.default` and the consumer's nixpkgs
with `overlays.consumer-nixpkgs`, so these Pythons follow the same split
as the artifacts. A consumer that extends a set composes its
`packageOverrides` with `old.packageOverrides` in
`python314.override (old: { ... })`, which keeps the packages under
`rocn` the derivations of the scope.

`rocm-sdk` is built for Python 3.11 to 3.14 (`distPythons` in
`pkgs/default.nix`), and the other packages for Python 3.12 to 3.14
(`wheelPythonVersions`). An overlay's attribute names cannot depend on
the set it is applied to, so the names exist on a set of any Python. On
a set of another Python, a package's value is a `throw` with the
versions ROCn builds it for, and `pythonPolyfill` binds nixpkgs' names
to those values.
