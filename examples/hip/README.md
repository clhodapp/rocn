# Building a HIP program with ROCn

This flake builds `saxpy`, a C++ program that computes `y = a * x + y`
on the GPU with a HIP kernel and with rocBLAS, and checks both results
against the CPU. It builds the program with `rocn.gfx120X.hipStdenv`,
for GPUs of the gfx120X family: the RX 9060, RX 9070 and Radeon AI PRO
R9700.

```zsh
nix run 'github:clhodapp/rocn?dir=examples/hip'
```

The program prints the GPU it runs on and a line for each result. On a
machine with several GPUs, `ROCR_VISIBLE_DEVICES` selects the GPUs that
ROCm reports to the program.

## How the flake is put together

`flake.nix` takes ROCn as an input and follows ROCn's nixpkgs pin, so
CMake and the other packages from nixpkgs are the builds that
cache.nixos.org has. Its `nixConfig` lists ROCn's binary cache, which
Nix offers to use when you run the flake.

`packages.default` is `rocn.gfx120X.hipStdenv.mkDerivation` over
`CMakeLists.txt` and `saxpy.hip`. `hipStdenv` is the nixpkgs stdenv of
ROCn's pin with these changes:

- The C and C++ compiler is TheRock's clang, under the nixpkgs compiler
  wrapper, which compiles HIP.
- `rocn.gfx120X.rocm`, the ROCm tree of the gfx120X family, is in the
  build inputs. `find_package(hip)` and `find_package(rocblas)` in
  `CMakeLists.txt` find their packages there.
- The configure of a CMake project gets the wrapped clang as
  `CMAKE_HIP_COMPILER`, and gfx1200 and gfx1201 as
  `CMAKE_HIP_ARCHITECTURES`, `GPU_TARGETS` and `AMDGPU_TARGETS`.

The binary cache has the gfx120X ROCm tree and the artifacts in it, so a
build of the flake downloads those and compiles `saxpy.hip` locally. For
a GPU of another family, replace `gfx120X` with its family from the
table in ROCn's README.

## Building by hand

`nix develop` opens a bash shell with the compiler and ROCm tree of
`hipStdenv`. A `cmake` run in that shell gets the stdenv's CMake flags
from `$cmakeFlags`:

```sh
nix develop
cmake $cmakeFlags -S . -B build
cmake --build build
./build/saxpy
```

Without `$cmakeFlags`, CMake takes the unwrapped clang of the ROCm tree
and the GPU targets of the machine it runs on.
