# SPDX-License-Identifier: MIT
#
# TheRock's external-builds/pytorch wheels for one Python, built against
# TheRock's Python packages of ROCm installed for it, at the commits of
# AMD's torch 2.15.0+rocm10.2.0 wheels: triton and torch.
{
  lib,
  callPackage,
  symlinkJoin,
  zlib,
  pip-purifier,
  # therock-toolchain: its GCC 13.3 stdenv and cmake-purifier scope.
  toolchain,
  # A Python of nixpkgs, and TheRock's Python packages of ROCm installed
  # for it (pkgs/rocm-sdk).
  python,
  rocmSdk,
  # The GPU targets, as PYTORCH_ROCM_ARCH lists them; empty for the
  # targets of the installed packages.
  rocmArch ? [ ],
  # A TheRock source tree, for external-builds/pytorch/build_prod_wheels.py.
  therockSrc,
  # ROCn's sources/ and locks/ directories.
  sourcesDir,
  locksDir,
}:
let
  tag = "cp${lib.replaceStrings [ "." ] [ "" ] python.pythonVersion}";
  # A Python build environment from a requirements file in sources/<name>,
  # locked by pip-purifier into locks/pip-<name>-<tag>.json.
  buildEnv =
    name:
    (pip-purifier.buildPipProject {
      src = lib.fileset.toSource {
        root = sourcesDir + "/${name}";
        fileset = sourcesDir + "/${name}";
      };
      lockFile = locksDir + "/pip-${name}-${tag}.json";
      inherit python;
    }).environment;
  wheel =
    args:
    callPackage ./wheel.nix (
      {
        inherit (toolchain) stdenv mkShell cmake-purifier;
        inherit rocmSdk rocmArch;
        inherit (python) sitePackages;
        lockDir = locksDir + "/cmake";
        lockName = "${args.pname}-${tag}";
      }
      // args
    );
  tritonVersion = "3.9.0+git0a6e13e6.rocm10.2.0";
in
{
  triton = wheel {
    pname = "triton";
    version = tritonVersion;
    src = callPackage ./triton-source.nix { };
    script = ./build-triton.sh;
    buildPython = buildEnv "triton";
    # libtriton links zlib with -lz. The prebuilt LLVM and NVIDIA tools
    # that triton downloads run against zlib and GCC's C++ runtime.
    buildInputs = [
      zlib
      toolchain.stdenv.cc.cc.lib
    ];
    prepareScript = ./triton-deps.sh;
    # The cache, and third_party/, where the download commands copy NVIDIA's
    # tools and the AMD code generator for the backends.
    prebuiltDirs = [
      ".triton-home/.triton"
      "third_party"
    ];
    scriptEnv = {
      ROCN_TRITON_SUFFIX = lib.removePrefix "3.9.0" tritonVersion;
      # The LLVM that triton downloads links zlib, which its CMake files
      # find as ZLIB::ZLIB, in the system directories of TheRock's CI
      # image. TheRock's TRITON_APPEND_CMAKE_ARGS turns off the
      # CMAKE_PREFIX_PATH variable of the environment, so the build names
      # the zlib of nixpkgs with ZLIB_ROOT, which find_package reads apart
      # from it.
      ZLIB_ROOT = symlinkJoin {
        name = "zlib-root";
        paths = [
          zlib.dev
          zlib.out
        ];
      };
    };
  };
  torch = wheel rec {
    pname = "torch";
    version = "2.15.0+rocm10.2.0";
    buildPython = buildEnv "pytorch";
    src = callPackage ./hipified-source.nix {
      src = callPackage ./source.nix { };
      python = buildPython;
    };
    script = ./build-torch.sh;
    scriptEnv = {
      ROCN_ROCM_INIT = ./rocm-init.py;
      ROCN_THEROCK_WHEELS = "${therockSrc}/external-builds/pytorch/build_prod_wheels.py";
      ROCN_TORCH_VERSION = version;
      ROCN_TRITON_REQUIREMENT = "triton==${tritonVersion}";
    };
  };
}
