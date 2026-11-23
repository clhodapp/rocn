# SPDX-License-Identifier: MIT
#
# A GCC installation prefix for clang's --gcc-toolchain: the headers and
# libraries of glibc and GCC in the layout clang looks for, as nixpkgs
# builds it for its ROCm LLVM (pkgs/development/rocm-modules/llvm). The
# clang that TheRock builds has no Nix wrapper, so without it clang finds
# neither the C library nor libstdc++. prebuilt.sh writes a config file
# naming it beside that clang.
{
  stdenv,
  symlinkJoin,
  glibc,
  gcc-unwrapped,
}:
let
  triple = stdenv.hostPlatform.config;
  headers = symlinkJoin {
    name = "rocn-gcc-prefix-headers";
    paths = [
      glibc.dev
      gcc-unwrapped.out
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
}
