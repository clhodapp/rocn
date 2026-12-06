# SPDX-License-Identifier: MIT
#
# A stdenv that compiles HIP: TheRock's clang and LLVM tools from a ROCm
# tree, under the compiler and linker wrappers of nixpkgs, with the tree
# in every build's inputs and the GPU targets of the tree's families as
# the default offload targets.
#
# The configuration files beside TheRock's clang (pkgs/prebuilt.sh) name
# the GCC 13.3 prefix of pkgs/gcc-prefix, whose C++ headers, startup files
# and libgcc the compiles and links use, and the dynamic linker; so the
# compiler wrapper takes no GCC. The wrappers add what they add for every
# compiler of nixpkgs: the include and library directories of the build
# inputs, and run paths to them.
{
  lib,
  runCommand,
  stdenv,
  overrideCC,
  wrapCCWith,
  wrapBintoolsWith,
  makeSetupHook,
  writeText,
}:
{
  # A ROCm tree (pkgs/rocm-tree.nix) with the amd-llvm and core-hip
  # artifacts.
  rocm,
  # The GPU targets, such as gfx1201.
  targets,
}:
let
  llvmBin = "${rocm}/lib/llvm/bin";

  # The LLVM tools under the names of binutils, as nixpkgs' llvm-binutils
  # links them (pkgs/development/compilers/llvm/common/bintools.nix).
  bintools-unwrapped =
    runCommand "rocn-llvm-binutils"
      {
        passthru = {
          isLLVM = true;
          targetPrefix = "";
        };
      }
      ''
        mkdir -p $out/bin
        ln -s ${llvmBin}/ld.lld $out/bin/ld.lld
        ln -s ${llvmBin}/ld.lld $out/bin/ld
        for tool in ar cxxfilt nm objcopy objdump ranlib readobj strip symbolizer; do
          ln -s ${llvmBin}/llvm-$tool $out/bin/llvm-$tool
        done
        ln -s ${llvmBin}/llvm-ar $out/bin/ar
        ln -s ${llvmBin}/llvm-ranlib $out/bin/ranlib
        ln -s ${llvmBin}/llvm-cxxfilt $out/bin/c++filt
        ln -s ${llvmBin}/llvm-nm $out/bin/nm
        ln -s ${llvmBin}/llvm-objcopy $out/bin/objcopy
        ln -s ${llvmBin}/llvm-strip $out/bin/strip
        ln -s ${llvmBin}/llvm-objdump $out/bin/objdump
        ln -s ${llvmBin}/llvm-readobj $out/bin/readelf
        ln -s ${llvmBin}/llvm-symbolizer $out/bin/addr2line
      '';

  # The drivers of TheRock's clang, and its resource directory, which the
  # compiler wrapper names with -resource-dir.
  clang-unwrapped =
    runCommand "rocn-clang"
      {
        passthru = {
          isClang = true;
          langC = true;
          langCC = true;
          version = "24.0.0";
          # The flag of this hardening option is a host flag, which the
          # GPU targets reject.
          hardeningUnsupportedFlags = [ "zerocallusedregs" ];
        };
      }
      ''
        mkdir -p $out/bin $out/lib
        for driver in clang clang++ clang-cpp; do
          ln -s ${llvmBin}/$driver $out/bin/$driver
        done
        ln -s ${rocm}/lib/llvm/lib/clang $out/lib/clang
      '';

  bintools = wrapBintoolsWith { bintools = bintools-unwrapped; };

  cc = wrapCCWith {
    cc = clang-unwrapped;
    inherit bintools;
    # The GCC is that of clang's configuration files, whose headers clang
    # finds through its standard include search, so the wrapper keeps that
    # search on (no -nostdlibinc).
    useCcForLibs = false;
    gccForLibs = null;
    # -mtls-dialect=gnu2, a machine flag of x86-64, is rejected by the GPU
    # targets of a HIP compile.
    # Clang runs the ld.lld of its own directory unless a -B directory
    # has one; this one is the linker wrapper, which adds the run paths.
    extraBuildCommands = ''
      sed -i 's/ *-nostdlibinc//' $out/nix-support/cc-cflags
      echo " -B${bintools}/bin/" >>$out/nix-support/cc-cflags
      sed -i "s/ *'-mtls-dialect=[^']*'//" $out/nix-support/add-local-cc-cflags-before.sh
    '';
  };

  targetList = lib.concatStringsSep ";" targets;
  # CMake's HIP language takes the clang of ROCM_PATH unless told
  # otherwise; it gets the wrapped one. The GPU targets go to that
  # language, to the GPU_TARGETS and AMDGPU_TARGETS variables of ROCm's
  # CMake projects, and to hipcc.
  targetsHook = makeSetupHook { name = "rocn-hip-targets"; } (
    writeText "rocn-hip-targets.sh" ''
      appendToVar cmakeFlags \
        "-DCMAKE_HIP_COMPILER=${cc}/bin/clang++" \
        "-DCMAKE_HIP_ARCHITECTURES=${targetList}" \
        "-DGPU_TARGETS=${targetList}" \
        "-DAMDGPU_TARGETS=${targetList}"
      export HCC_AMDGPU_TARGET=${lib.concatStringsSep "," targets}
    ''
  );
in
(overrideCC stdenv cc).override (old: {
  extraBuildInputs = (old.extraBuildInputs or [ ]) ++ [
    rocm
    targetsHook
  ];
})
