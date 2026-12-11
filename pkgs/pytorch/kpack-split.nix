# SPDX-License-Identifier: MIT
#
# The split of a wheel with GPU code for many targets into a host wheel
# and wheels of device code, as TheRock's CI splits the torch and
# torchvision wheels before publishing them
# (.github/workflows/multi_arch_build_portable_linux_pytorch_wheels.yml):
# rocm_kpack.tools.split_python_wheels, from TheRock's rocm-systems.
# Each device wheel is also a separate package (passthru.devicePackages),
# with its files at their paths relative to site-packages, for the trees
# of pkgs/rocm-sdk/tree.py.
{
  lib,
  stdenvNoCC,
  applyPatches,
  python3,
  binutils-unwrapped,
  # A TheRock source tree, for rocm-systems/shared/kpack and
  # rocm-systems/python/rocm-bootstrap.
  therockSrc,
  # A ROCm tree with TheRock's clang-offload-bundler (rocm-hip).
  rocmHip,
}:
let
  # rocm_kpack and rocm_bootstrap run from the source tree, as TheRock's
  # CI installs them (pip install -e).
  splitter = python3.withPackages (ps: [
    ps.msgpack
    ps.zstandard
  ]);
  # The target table of rocm_bootstrap names no gfx1170 or gfx1171, which
  # TheRock's release does not build for; the patch adds them as LLVM
  # defines them.
  rocmBootstrap = applyPatches {
    name = "rocm-bootstrap-source";
    src = "${therockSrc}/rocm-systems/python/rocm-bootstrap";
    patches = [ ./rocm-bootstrap-gfx117x.patch ];
  };
  pythonPath = "${therockSrc}/rocm-systems/shared/kpack/python:${rocmBootstrap}/python";
in
{
  # The wheel package of pkgs/pytorch/wheel.nix to split.
  wheel,
  # The prefix of the device wheels' names, such as amd-torch-device.
  devicePackagePrefix,
  # The package directory the device files go under, such as torch.
  overlayRoot,
  # A preset of database handlers (rocm_kpack.database_handlers), such
  # as torch-fat for aotriton's kernel images; null for none.
  wheelType ? null,
  # For each GPU target, the device wheels it installs, by the part of
  # their names after the prefix, as the host wheel's device-<target>
  # extras list them; the split fails when the extras differ.
  chains,
}:
let
  wheelPrefix = lib.replaceStrings [ "-" ] [ "_" ] devicePackagePrefix;
  expected = builtins.toFile "device-chains.json" (builtins.toJSON chains);
  devicePackage =
    split: key:
    stdenvNoCC.mkDerivation {
      pname = "${devicePackagePrefix}-${key}";
      inherit (wheel) version;
      nativeBuildInputs = [ python3 ];
      buildCommand = ''
        python3 -m zipfile -e ${split}/${wheelPrefix}_${key}-*.whl $out
      '';
    };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "${wheel.pname}-split";
  inherit (wheel) version;
  nativeBuildInputs = [
    splitter
    binutils-unwrapped
  ];
  buildCommand = ''
    mkdir $out
    # The splitter extracts the wheel into a directory next to it.
    mkdir stage
    ln -s ${wheel}/*.whl stage/
    PYTHONPATH=${pythonPath} python -m rocm_kpack.tools.split_python_wheels \
      --input stage/*.whl \
      --output-dir $out \
      --device-package-prefix ${devicePackagePrefix} \
      --overlay-root ${overlayRoot}/ \
      ${lib.optionalString (wheelType != null) "--wheel-type ${wheelType}"} \
      --device-requires-dist "rocm-sdk-device-@GFXARCH@ == 10.2.0" \
      --compression zstd \
      --clang-offload-bundler ${rocmHip}/lib/llvm/bin/clang-offload-bundler \
      -j $NIX_BUILD_CORES
    rm -rf $out/.kpack_staging
    python ${./check-device-chains.py} $out ${devicePackagePrefix} ${expected}
  '';
  passthru = {
    inherit wheel chains;
    devicePackages = lib.genAttrs (lib.unique (lib.concatLists (builtins.attrValues chains))) (
      devicePackage finalAttrs.finalPackage
    );
  };
})
