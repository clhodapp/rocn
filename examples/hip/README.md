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

`packages.default` builds `CMakeLists.txt` and `saxpy.hip` with
`rocn.gfx120X.hipStdenvWithPackages (rocmPkgs: [ rocmPkgs.blas ])`, the
nixpkgs stdenv of ROCn's pin with these changes:

- The C and C++ compiler is TheRock's clang, under the nixpkgs compiler
  wrapper, which compiles HIP.
- A ROCm tree is in the build inputs, with rocBLAS (the `blas`
  artifact), the artifacts it depends on, and the clang and HIP
  artifacts. `find_package(hip)` and `find_package(rocblas)` in
  `CMakeLists.txt` find their packages there.
- The configure of a CMake project gets the wrapped clang as
  `CMAKE_HIP_COMPILER`, and gfx1200 and gfx1201 as
  `CMAKE_HIP_ARCHITECTURES`, `GPU_TARGETS` and `AMDGPU_TARGETS`.

The program's run paths point into that tree, so the program keeps it in
its closure, 5.6 GiB in all. With `rocn.gfx120X.hipStdenv`, the tree is
`rocn.gfx120X.rocm`, with every gfx120X artifact, and the closure is
26.2 GiB. To use other ROCm libraries, add their artifacts to the
selection.

The binary cache has the artifacts, so a build of the flake downloads
them, assembles the tree, and compiles `saxpy.hip` locally. For a GPU of
another family, replace `gfx120X` with its family from the table in
ROCn's README.

## Building by hand

`nix develop` opens a bash shell with the compiler and ROCm tree of the
stdenv. A `cmake` run in that shell gets the stdenv's CMake flags from
`$cmakeFlags`:

```sh
nix develop
cmake $cmakeFlags -S . -B build
cmake --build build
./build/saxpy
```

Without `$cmakeFlags`, CMake takes the unwrapped clang of the ROCm tree
and the GPU targets of the machine it runs on.
