# SPDX-License-Identifier: MIT
#
# TheRock's rocm-sdk-device-<target> package for one GPU target: the
# files of its wheel, at their paths relative to site-packages, for the
# trees of tree.nix. One package serves every Python. Its libraries,
# such as MIOpen's per-target grouped-convolution library, find the host
# libraries through run paths relative to $ORIGIN, as in a tree.
{
  lib,
  stdenv,
  autoPatchelfHook,
  python3,
  # TheRock's patchelf (therock-patchelf), which autoPatchelf runs.
  patchelf,
  wheels,
  target,
  # A host install (rocm-sdk with hostOnly) whose libraries the device
  # libraries link against; any Python's install has the same layout
  # under site-packages.
  host,
}:
let
  hostSite = "${host}/${host.python.sitePackages}";
  hostKpackSite = "${host.kpackLibs}/${host.python.sitePackages}";
in
stdenv.mkDerivation {
  pname = "rocm-sdk-device-${target}";
  inherit (wheels) version;
  dontUnpack = true;
  nativeBuildInputs = [
    patchelf
    autoPatchelfHook
    python3
  ];
  buildInputs = wheels.libraries;
  dontFixup = true;
  # The artifacts the wheel is made of, as inputs alone (pkgs/rocm-sdk).
  ROCN_ARTIFACTS = wheels.artifacts;
  installPhase = ''
    runHook preInstall
    wheel=(${wheels}/rocm_sdk_device_${target}-*.whl)
    [ -e "''${wheel[0]}" ] || { echo "no rocm-sdk-device wheel for ${target}" >&2; exit 1; }
    python3 -m zipfile -e "''${wheel[0]}" $out
    chmod -R u+w $out
    addAutoPatchelfSearchPath ${hostSite}
    addAutoPatchelfSearchPath ${hostKpackSite}
    autoPatchelf $out
    python3 ${./relative-runpaths.py} ${patchelf}/bin/patchelf $out ${hostSite} ${hostKpackSite}
    chmod -R a-w $out
    runHook postInstall
  '';
}
