# gcc-prefix

A GCC installation prefix for clang's `--gcc-toolchain`: the headers and
libraries of glibc and GCC 13, laid out the way clang looks for them.
The clang that TheRock compiles has no Nix compiler wrapper, so without
this prefix it finds neither the C library nor libstdc++. `prebuilt.sh`
writes a clang configuration file that names it.

The C++ headers, startup files and libgcc come from GCC 13 (version
chosen to align with upstream TheRock). The shared libstdc++ is the newer
one of nixpkgs, so a ROCn program and the nixpkgs libraries it loads
share one libstdc++.
`default.nix` explains why.
