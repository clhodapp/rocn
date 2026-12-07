# SPDX-License-Identifier: MIT
#
# The JAX ROCm plugin and PJRT wheels of TheRock's external-builds/jax for
# one Python, jax_rocm<major>_plugin and jax_rocm<major>_pjrt 0.11.2,
# built from ROCm/jax (source.nix) against TheRock's Python packages of
# ROCm installed for it (pkgs/rocm-sdk) by build-jax.sh. What the build
# downloads comes from the cmake-purifier lockfile
# locks/cmake/<lockName>.json, replayed by cmake-purifier's replayHook;
# `cmake-purifier lock -- bash build-jax.sh`, run in passthru.lockShell,
# writes it. jaxlib is not built; TheRock installs it from PyPI.
{
  lib,
  callPackage,
  applyPatches,
  # The build environment of TheRock's CI image, mkShell with it, and
  # cmake-purifier's scope (pkgs/therock-toolchain).
  stdenv,
  mkShell,
  cmake-purifier,
  bazel_8,
  jdk,
  python3,
  git,
  which,
  unzip,
  zip,
  auto-patchelf,
  zlib,
  # TheRock's Python packages of ROCm installed for the wheels' Python.
  rocmSdk,
  python,
  # The GPU targets.
  rocmArch,
  lockDir,
}:
let
  source = callPackage ./source.nix { };
  # rules_python resolves the Python packages through Google's mirror of
  # PyPI, whose download URLs carry no file name, so pip-purifier's PyPI
  # handler, which writes the index pages from the files a lock run
  # fetched, by their names, cannot list them. The build resolves them
  # through PyPI, whose files are those the requirements lock pins.
  src = applyPatches {
    name = "jax-source";
    src = source;
    postPatch = ''
      substituteInPlace MODULE.bazel --replace-fail \
        'experimental_index_url = "https://us-python.pkg.dev/ml-oss-artifacts-published/pypi-mirror/simple"' \
        'experimental_index_url = "https://pypi.org/simple"'
    '';
  };
  tag = "cp${lib.replaceStrings [ "." ] [ "" ] python.pythonVersion}";
  lockName = "jax-rocm-plugin-${tag}";
  env = {
    ROCN_ROCM_ROOT = "${rocmSdk}/${python.sitePackages}/_rocm_sdk_devel";
    ROCN_ROCM_ARCH = lib.concatStringsSep "," rocmArch;
    ROCN_PYTHON_VERSION = python.pythonVersion;
    ROCN_JAX_COMMIT = source.rev;
    ROCN_VERSION_SUFFIX = "+rocm10.2.0";
    ROCN_PATCH_PREBUILT = ./patch-prebuilt.sh;
    # The dynamic loader of the store, for the programs the build links
    # and runs: the hermetic toolchain links against a sysroot whose
    # loader, /lib64/ld-linux-x86-64.so.2, the Nix sandbox does not have.
    ROCN_DYNAMIC_LINKER = stdenv.cc.bintools.dynamicLinker;
    # Libraries that the downloaded programs need and do not bring, which
    # TheRock's build image has in its system directories.
    ROCN_PREBUILT_LIBS = lib.makeLibraryPath [
      stdenv.cc.cc.lib
      zlib
    ];
  };
  # build.py runs under nixpkgs' python3, as under the build image's
  # Python 3.12; Bazel builds with the CPython it downloads for
  # ROCN_PYTHON_VERSION.
  tools = [
    bazel_8
    jdk
    python3
    git
    which
    unzip
    zip
    auto-patchelf
  ];
in
stdenv.mkDerivation (
  env
  // {
    pname = "jax-rocm-plugin";
    version = "0.11.2+rocm10.2.0";
    inherit src;
    nativeBuildInputs = tools ++ [
      (cmake-purifier.replayHook { lockFile = lockDir + "/${lockName}.json"; })
    ];
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      bash ${./build-jax.sh}
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp dist/*.whl $out/
      runHook postInstall
    '';
    # The wheels are installed later, into the Python that uses them.
    dontFixup = true;
    passthru.lockShell = mkShell (
      env
      // {
        name = "jax-rocm-plugin-lock";
        packages = tools ++ [ cmake-purifier.cmake-purifier ];
        ROCN_SRC = src;
        ROCN_BUILD = ./build-jax.sh;
        ROCN_LOCK_NAME = lockName;
      }
    );
  }
)
