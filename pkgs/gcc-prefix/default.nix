# SPDX-License-Identifier: MIT
#
# A GCC installation prefix for clang's --gcc-toolchain: the headers and
# libraries of glibc and GCC in the layout clang looks for, as nixpkgs
# builds it for its ROCm LLVM (pkgs/development/rocm-modules/llvm). The
# clang that TheRock builds has no Nix wrapper, so without it clang finds
# neither the C library nor libstdc++. prebuilt.sh writes a config file
# naming it beside that clang.
#
# The C++ headers, the startup files and libgcc come from GCC 13, which
# TheRock's CI builds with (gcc-toolset-13 in dockerfiles/). HIP's
# host_defines.h defines `__noinline__` as nothing for a C++ compile, and
# the <format> of later GCCs writes `[[__gnu__::__noinline__]]`, which
# then does not parse. The shared libstdc++ is the one of nixpkgs' GCC,
# which runs code compiled against older headers, so the libraries of
# nixpkgs that a ROCn program loads use the same libstdc++ as ROCn.
{
  lib,
  stdenv,
  symlinkJoin,
  glibc,
  # The GCC of pkgs/default.nix's `compiler`.
  gcc,
  gcc-unwrapped,
}:
let
  triple = stdenv.hostPlatform.config;
  headers = symlinkJoin {
    name = "rocn-gcc-prefix-headers";
    paths = [
      glibc.dev
      gcc.cc.out
    ];
    postBuild = ''
      rm -rf $out/{bin,libexec,nix-support,lib64,share,etc}
      rm -f $out/lib/gcc/${triple}/*/plugin/include/auto-host.h
      mkdir $TMPDIR/headers
      mv $out/* $TMPDIR/headers
      cp -Lr --no-preserve=mode $TMPDIR/headers/* $out/
      versioned="$(echo $out/include/c++/*/)"
      mv "$versioned"/* $out/include/c++/
      rm -rf "$versioned"
    '';
  };
in
symlinkJoin {
  name = "rocn-gcc-prefix";
  paths = [
    headers
    glibc
    gcc-unwrapped.lib
  ];
  postBuild = ''
    rm -rf $out/{bin,libexec,nix-support,lib64,share,etc}
    rm -f $out/lib/ld-linux-x86-64.so.2
    ln -s $out $out/${triple}
  '';
  # The library directories that the programs clang links load from at
  # run time: glibc's, and nixpkgs' GCC runtime, which holds the shared
  # libstdc++. A run path to these, rather than to the prefix, keeps the
  # headers and GCC 13 out of a program's closure.
  passthru.runtimeLibDirs = [
    "${lib.getLib glibc}/lib"
    "${gcc-unwrapped.lib}/lib"
  ];
}
