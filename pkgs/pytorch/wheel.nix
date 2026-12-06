# SPDX-License-Identifier: MIT
#
# One wheel of TheRock's external-builds/pytorch, built as its
# build_prod_wheels.py builds it on Linux: a build script (build-*.sh) in
# the wheel's source tree, with TheRock's Python packages of ROCm installed
# and the wheel's Python build requirements (sources/<name>, locked by
# pip-purifier). What the build downloads comes from the cmake-purifier
# lockfile locks/cmake/<lockName>.json, replayed by cmake-purifier's
# replayHook. `cmake-purifier lock -- bash <script>`, run in
# passthru.lockShell, writes it.
{
  lib,
  # The GCC 13.3 build environment of TheRock's CI image, and mkShell with
  # it.
  stdenv,
  mkShell,
  git,
  pkg-config,
  # cmake-purifier's scope as therock-toolchain sets it up.
  cmake-purifier,
  pname,
  version,
  src,
  # The build script, which leaves the wheel in dist/.
  script,
  # The wheel's Python build environment.
  buildPython,
  # TheRock's Python packages of ROCm for that Python (pkgs/rocm-sdk).
  rocmSdk,
  sitePackages,
  # The GPU targets, as PYTORCH_ROCM_ARCH lists them; empty for the
  # targets of the installed packages.
  rocmArch,
  # Further environment of the build script.
  scriptEnv ? { },
  # Libraries the build links that TheRock's CI image has installed in
  # its system directories.
  buildInputs ? [ ],
  # A script that downloads, before the build script, prebuilt programs
  # that the build runs, and the directories under the source tree that
  # it downloads them to, whose programs autoPatchelf gives the dynamic
  # loader and libraries of the Nix build before the build script runs.
  prepareScript ? null,
  prebuiltDirs ? [ ],
  autoPatchelfHook,
  lockDir,
  lockName,
}:
let
  env = {
    ROCN_WHEEL_ENV = ./build-wheel-env.sh;
    ROCN_ROCM_ARCH = lib.concatStringsSep ";" rocmArch;
    PYTHONPATH = "${rocmSdk}/${sitePackages}";
    # GCC's C++ runtime, which TheRock's CI image has in its system
    # directories, for prebuilt programs that the build runs.
    ROCN_SYSTEM_LIBRARY_PATH = lib.makeLibraryPath [ stdenv.cc.cc.lib ];
  }
  // scriptEnv;
in
stdenv.mkDerivation (
  env
  // {
    inherit
      pname
      version
      src
      buildInputs
      ;
    nativeBuildInputs = [
      buildPython
      git
      pkg-config
      (cmake-purifier.replayHook { lockFile = lockDir + "/${lockName}.json"; })
    ]
    ++ lib.optional (prebuiltDirs != [ ]) autoPatchelfHook;
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      ${lib.optionalString (prepareScript != null) ''
        bash ${prepareScript}
        ${lib.concatMapStrings (dir: ''
          autoPatchelf ${lib.escapeShellArg dir}
        '') prebuiltDirs}
      ''}
      bash ${script}
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp dist/*.whl $out/
      runHook postInstall
    '';
    # The wheel is installed later, into the Python that uses it.
    dontFixup = true;
    passthru.lockShell = mkShell (
      env
      // {
        name = "${pname}-lock";
        inherit buildInputs;
        packages = [
          buildPython
          git
          pkg-config
          cmake-purifier.cmake-purifier
        ];
        ROCN_SRC = src;
        ROCN_BUILD = script;
        ROCN_LOCK_NAME = lockName;
      }
    );
  }
)
