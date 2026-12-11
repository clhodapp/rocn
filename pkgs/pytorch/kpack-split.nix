# SPDX-License-Identifier: MIT
#
# The split of a wheel with GPU code for many targets into a host wheel
# and a wheel of device code for each target, as TheRock's CI splits the
# torch and torchvision wheels before publishing them
# (.github/workflows/multi_arch_build_portable_linux_pytorch_wheels.yml):
# rocm_kpack.tools.split_python_wheels, from TheRock's rocm-systems.
{
  lib,
  stdenvNoCC,
  python3,
  binutils-unwrapped,
  # A TheRock source tree, for rocm-systems/shared/kpack and
  # rocm-systems/python/rocm-bootstrap.
  therockSrc,
  # A ROCm tree with TheRock's clang-offload-bundler (rocm-hip).
  rocmHip,
}:
let
  fromSource =
    pname: dir:
    python3.pkgs.buildPythonPackage {
      inherit pname;
      version = "10.2.0";
      pyproject = true;
      src = "${therockSrc}/rocm-systems/${dir}";
      build-system = [ python3.pkgs.setuptools ];
      dependencies = with python3.pkgs; [
        msgpack
        zstandard
      ];
      doCheck = false;
    };
  splitter = python3.withPackages (_: [
    (fromSource "rocm-bootstrap" "python/rocm-bootstrap")
    (fromSource "rocm-kpack" "shared/kpack")
  ]);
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
}:
stdenvNoCC.mkDerivation {
  pname = "${wheel.pname}-split";
  inherit (wheel) version;
  nativeBuildInputs = [
    splitter
    binutils-unwrapped
  ];
  buildCommand = ''
    mkdir $out
    python -m rocm_kpack.tools.split_python_wheels \
      --input ${wheel}/*.whl \
      --output-dir $out \
      --device-package-prefix ${devicePackagePrefix} \
      --overlay-root ${overlayRoot}/ \
      ${lib.optionalString (wheelType != null) "--wheel-type ${wheelType}"} \
      --device-requires-dist "rocm-sdk-device-@GFXARCH@ == 10.2.0" \
      --compression zstd \
      --clang-offload-bundler ${rocmHip}/lib/llvm/bin/clang-offload-bundler \
      -j $NIX_BUILD_CORES
  '';
  passthru = {
    inherit wheel;
  };
}
