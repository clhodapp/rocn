# SPDX-License-Identifier: MIT
#
# TheRock's Python packages of ROCm, the `rocm` sdist and the rocm-sdk-*
# wheels, which PyTorch builds against and loads its ROCm libraries
# through. build_tools/build_python_packages.py lays the artifacts out
# as packages and builds them, as TheRock's release does, from one
# directory that holds the artifacts of every package of the release.
{
  lib,
  # The GCC 13.3 build environment of TheRock's CI image
  # (pkgs/therock-toolchain); the packager compiles launcher programs
  # for the packages' executables with its cc.
  stdenv,
  file,
  # A TheRock source tree, for its build_tools/ and cmake/.
  src,
  # TheRock's Python environment (therock-python).
  python,
  # TheRock's patchelf (therock-patchelf), with which the packager adds
  # the run paths between the packages.
  patchelf,
  version,
  # The artifact packages of the release: the generic ones and those of
  # each GPU family in `families`.
  artifacts,
  # The GPU families the wheels cover, as TheRock names them.
  families,
}:
stdenv.mkDerivation {
  pname = "rocm-python-wheels";
  inherit version;
  dontUnpack = true;
  nativeBuildInputs = [
    python
    patchelf
  ];
  # The packager tells file types apart with python-magic, which loads
  # libmagic by name, as TheRock's CI image has it installed.
  LD_LIBRARY_PATH = lib.makeLibraryPath [ file ];
  # The wheels keep the run paths and symbols the packager gives them.
  dontFixup = true;
  passthru = {
    inherit families artifacts;
    # The libraries of nixpkgs that the artifacts link against without a
    # run path (passthru.libraries of build-artifact.nix).
    libraries = lib.unique (lib.concatMap (a: a.passthru.libraries) artifacts);
  };
  buildPhase = ''
    runHook preBuild
    # The build of each family has the `_generic` directories of its
    # artifacts too. TheRock's release keeps one copy of each, the one
    # that the per-family jobs upload last under the same name
    # (`artifact_manager.py push`); the first family's copy is kept here.
    mkdir artifacts
    for artifact in ${lib.escapeShellArgs artifacts}; do
      for dir in "$artifact"/artifacts/*; do
        if [ -d "$dir" ] && [ ! -e "artifacts/$(basename "$dir")" ]; then
          ln -s "$dir" artifacts/
        fi
      done
    done
    # The packager copies its package templates from build_tools/ and
    # then writes into the copies, so it runs from a writable copy.
    mkdir therock
    cp -r --no-preserve=mode ${src}/build_tools ${src}/cmake ${src}/BUILD_TOPOLOGY.toml therock/
    patch -d therock -p1 -i ${./devel-copy-writable.patch}
    python3 therock/build_tools/build_python_packages.py \
      --artifact-dir artifacts \
      --dest-dir packages \
      --version ${version} \
      --linux-amdgpu-families ${lib.escapeShellArg (lib.concatStringsSep "," families)}
    runHook postBuild
  '';
  # The sdist and wheels, without the package trees they were built from.
  installPhase = ''
    runHook preInstall
    mv packages/dist $out
    runHook postInstall
  '';
}
