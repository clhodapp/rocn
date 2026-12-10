# SPDX-License-Identifier: MIT
#
# TheRock's external-builds/pytorch wheels of one torch release for one
# Python, built against TheRock's Python packages of ROCm installed for
# it, at the commits of AMD's torch <version>+rocm10.2.0 wheels
# (releases.nix): triton, torch and its companions, and UCCL.
{
  lib,
  callPackage,
  symlinkJoin,
  applyPatches,
  zlib,
  rdma-core,
  gflags,
  gtest,
  elfutils,
  numactl,
  libnl,
  pip-purifier,
  # therock-toolchain: its stdenv and cmake-purifier scope.
  toolchain,
  # The environment script of the wheel builds, and the patches applied to
  # the source of triton (pkgs/compilers.nix).
  wheelEnv,
  tritonPatches,
  # A Python of nixpkgs, and TheRock's Python packages of ROCm installed
  # for it (pkgs/rocm-sdk).
  python,
  rocmSdk,
  # The GPU targets, as PYTORCH_ROCM_ARCH lists them; empty for the
  # targets of the installed packages.
  rocmArch ? [ ],
  # The torch release, a key of releases.nix; null for its default.
  release ? null,
  # A TheRock source tree, for external-builds/pytorch/build_prod_wheels.py.
  therockSrc,
  # ROCn's sources/ and locks/ directories.
  sourcesDir,
  locksDir,
  # The GPU families of the packages, joined with "-", such as gfx110X. A
  # wheel whose downloads depend on the GPU targets, as torch's do, reads
  # locks/cmake/<lock name>-<lockVariant>.json when that file exists, and
  # the shared <lock name>.json otherwise. Its lock shell writes the file
  # for these families.
  lockVariant ? null,
}:
let
  tag = "cp${lib.replaceStrings [ "." ] [ "" ] python.pythonVersion}";
  releases = callPackage ./releases.nix { };
  isDefault = release == null || release == releases.default;
  sources = releases.${if isDefault then releases.default else release};
  # The suffix of the requirements, the lockfiles and the attributes of a
  # release other than the default.
  suffix = lib.optionalString (!isDefault) "-${release}";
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
    let
      shared = args.lockName or "${args.pname}-${tag}";
      variant = "${shared}-${lockVariant}";
      hasVariant = lockVariant != null && builtins.pathExists (locksDir + "/cmake/${variant}.json");
    in
    callPackage ./wheel.nix (
      {
        inherit (toolchain) stdenv mkShell cmake-purifier;
        inherit rocmSdk rocmArch wheelEnv;
        inherit (python) sitePackages;
        lockDir = locksDir + "/cmake";
      }
      // args
      // {
        lockName = if hasVariant then variant else shared;
        lockShellName = if lockVariant != null then variant else shared;
      }
    );
  tritonVersion = "3.9.0+git0a6e13e6.rocm10.2.0";
  # The system libraries that UCCL's container installs with dnf and its
  # plugin, p2p module and EP module link. gflags and gtest are built with
  # the GCC 13.3 of the build, as the container's packages are built with
  # a GCC no newer than the container's compiler, so that the test
  # programs linked against them find the C++ runtime symbols they use.
  uccl-libraries = [
    rdma-core
    (gflags.override { inherit (toolchain) stdenv; })
    (gtest.override { inherit (toolchain) stdenv; })
    elfutils
    zlib
    numactl
    libnl
  ];
  triton = wheel {
    pname = "triton";
    version = tritonVersion;
    src =
      let
        src = callPackage ./triton-source.nix { };
      in
      if tritonPatches == [ ] then
        src
      else
        applyPatches {
          name = "triton-source";
          inherit src;
          patches = tritonPatches;
        };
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
    version = "${sources.version}+rocm10.2.0";
    lockName = "torch${suffix}-${tag}";
    buildPython = buildEnv "pytorch${suffix}";
    src = callPackage ./hipified-source.nix {
      src =
        if sources ? torchPatches then
          applyPatches {
            name = "pytorch-source";
            src = sources.torch;
            patches = sources.torchPatches;
          }
        else
          sources.torch;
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
  # A wheel that TheRock builds after torch, against torch and triton
  # installed, in torch's Python build environment. Its version is the one
  # in its source's version.txt (companionVersions in releases.nix) with
  # TheRock's suffix.
  companion =
    pname: args:
    let
      src = sources.${pname};
      buildPython = buildEnv "pytorch${suffix}";
      # On a release branch, TheRock strips the trailing a0 that
      # torchvision's and torchaudio's version.txt can keep
      # (strip_legacy_a0 in build_prod_wheels.py).
      base = sources.companionVersions.${pname};
      version = "${if pname == "apex" then base else lib.removeSuffix "a0" base}+rocm10.2.0";
    in
    wheel (
      {
        inherit
          pname
          version
          src
          buildPython
          ;
        installedWheels = callPackage ./installed-wheels.nix {
          inherit python;
          wheels = [
            torch
            triton
          ];
        };
        script = ./build-${pname}.sh;
        scriptEnv.ROCN_BUILD_VERSION = version;
        lockName = "${pname}${suffix}-${tag}";
      }
      // args
    );
  torchLock = "locks/cmake/torch${suffix}-${tag}.json";
in
# In the nixpkgs of ROCn, a Python 3.11 environment with torch cannot be
# evaluated: torch requires fsspec, the fsspec of nixpkgs depends on
# aiohttp, and through proxy-py, httpx, pytest-trio and trio on pyopenssl,
# which builds its documentation with sphinx, and nixpkgs marks sphinx 9.1
# broken on Python 3.11.
assert lib.assertMsg (lib.versionAtLeast python.pythonVersion "3.12")
  "Cannot build torch ${sources.version} for Python ${python.pythonVersion}: in the nixpkgs of ROCn, torch's dependency fsspec depends, through aiohttp, proxy-py, httpx, pytest-trio, trio and pyopenssl, on sphinx, which nixpkgs marks broken on Python ${python.pythonVersion}.";
assert lib.assertMsg (builtins.pathExists (locksDir + "/cmake/torch${suffix}-${tag}.json"))
  "Cannot build torch ${sources.version} for Python ${python.pythonVersion}: its build downloads come from the lockfile ${torchLock}, which ROCn does not have. The lock run of the torch wheel, in its passthru.lockShell, writes it.";
{
  inherit triton torch;
  torchvision = companion "torchvision" { };
  torchaudio = companion "torchaudio" { };
  apex = companion "apex" { };
}
# UCCL builds at main as of the TheRock release, against each torch
# release, since its EP module is a torch extension. Its wheel is for the
# stable ABI of Python 3.12 and later, so the build for any of those
# Pythons serves them all.
// {
  uccl = wheel {
    pname = "uccl";
    lockName = "uccl${suffix}-${tag}";
    version = "0.1.1+rocm10.2.0";
    src = applyPatches {
      name = "uccl-source";
      src = callPackage ./uccl-source.nix { };
      patches = [
        ./uccl-rccl-quote-host-os-id.patch
        ./uccl-rdma-skip-musa-plugin.patch
        ./uccl-ep-hip-launch.patch
      ];
    };
    script = ./build-uccl.sh;
    buildPython = buildEnv "uccl";
    # ep/setup.py builds a torch extension.
    installedWheels = callPackage ./installed-wheels.nix {
      inherit python;
      wheels = [
        torch
        triton
      ];
    };
    # rccl's configure, which writes the nccl.h header, runs the CMake of
    # the build image.
    tools = [ toolchain.cmake ];
    buildInputs = uccl-libraries;
    # ep/setup.py compiles with hipcc, TheRock's clang, which finds the
    # headers and libraries of uccl-libraries through CPATH and
    # LIBRARY_PATH, where a compiler finds them in the system directories
    # of the container. The compiler wrapper of the GCC build gives them to
    # g++.
    scriptEnv = {
      CPATH = lib.makeSearchPathOutput "dev" "include" uccl-libraries;
      LIBRARY_PATH = lib.makeLibraryPath uccl-libraries;
    };
  };
}
