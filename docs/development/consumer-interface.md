# Consumer interface

A design for what a package built on ROCn uses: a ROCm tree, a stdenv
that compiles HIP, and Python packages. None of it is built yet.

## Shape

Everything that depends on the GPU family lives in one scope per family,
inside `pkgs.rocn`:

| Attribute | What it is |
|---|---|
| `pkgs.rocn.<family>.rocm` | Every artifact of the family and every artifact built once, merged into one ROCm prefix |
| `pkgs.rocn.<family>.hipStdenv` | A stdenv whose compiler is TheRock's clang, wrapped, that compiles HIP for the family |
| `pkgs.rocn.<family>.pythonOverrides` | A Python package-set overlay with `rocm-sdk`, `triton`, `torch`, `torchvision`, `torchaudio`, `apex` and `uccl` |
| `pkgs.rocn.forFamilies [ <family> ... ]` | A scope of the same shape for several families |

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
let
  python = pkgs.python314.override {
    packageOverrides = pkgs.rocn.gfx120X.pythonOverrides;
  };
in
python.withPackages (ps: [ ps.torch ps.torchvision ])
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

## The HIP stdenv

`<family>.hipStdenv` is nixpkgs' `overrideCC` of the stdenv with
TheRock's clang from `<family>.rocm`, wrapped by `wrapCCWith`. The
nixpkgs wrapper supplies what the clang configuration file of
`pkgs/prebuilt.sh` supplies to the artifact builds: the glibc headers,
the C++ headers, the dynamic linker and the run paths.

The stdenv also:

- puts `<family>.rocm` in the build inputs, so CMake finds `hip`,
  `rocblas` and the other packages by their config files;
- sets the default offload targets to the GPUs of the family (`--offload-arch`
  for each, and `GPU_TARGETS` and `AMDGPU_TARGETS` for CMake projects).

## The Python packages

`pythonOverrides` is a function `final: prev: { ... }` for
`python.override { packageOverrides = ...; }` or for nixpkgs'
`pythonPackagesExtensions`. Each package is `buildPythonPackage` with
`format = "wheel"` over the wheel that `rocm-python-wheels.forPytorch`
builds for that Python, so the wheels themselves keep being built as
they are now. The packages:

- take their Python dependencies (numpy, filelock, sympy, networkx and
  the others of each wheel's metadata) from the package set they are
  added to;
- put `rocm-sdk` in `torch`'s dependencies, which reads the ROCm
  libraries through it;
- give `triton` a C compiler at run time, for the helper it compiles on
  first use;
- give `uccl` rdma-core's `libibverbs`, which it opens with `dlopen`.

## Open questions

- **The C++ headers of the stdenv.** ROCn's artifacts compile against
  the headers of GCC 13.3, as TheRock does, and link the newer libstdc++
  of nixpkgs at run time. The stdenv can give consumer code the headers
  of GCC 13.3, which match the artifacts, or those of the GCC of ROCn's
  nixpkgs, which match the libstdc++ the programs load. The design
  proposes the GCC of ROCn's nixpkgs: the C++ headers of ROCm's public
  interfaces build with either, and GCC 13.3 is there to match TheRock's
  build, not its consumers.
- **Torch releases.** TheRock 10.2.0 also builds torch 2.13 and 2.14.
  The design proposes `torch` for 2.15 and `torch_2_14` and `torch_2_13`
  beside it, as nixpkgs names versions, each with its matching triton
  and companions.
- **JAX.** Its packages join `pythonOverrides` once ROCn builds TheRock's
  `external-builds/jax`.
