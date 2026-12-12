# SPDX-License-Identifier: MIT
#
# TheRock's Python packages of ROCm installed for one Python and a set of
# GPU targets, as `pip install rocm[libraries]` with the device extra of
# each target installs them: a tree of symlinks to a host install
# (rocm-sdk with hostOnly) and to the device package of each target
# (device.nix), with a copy of each file of the host install's kpackLibs
# output (split-kpack.py). The copies are reflinks on a file system that
# has them.
#
# The devel package of the `rocm[devel]` extra is a separate package, in
# the install's optional-dependencies.devel: the devel files of the host
# install, linked into the libraries install of the same targets.
{
  lib,
  runCommand,
  python3,
  host,
  # The device packages of the targets.
  devices,
}:
let
  inherit (host) python;
  # The host install's out output holds the libraries, and its devel output
  # the files of rocm-sdk-devel.
  tree = mode: files: libraries: ''
    ${python3.interpreter} ${./tree.py} ${mode} $out ${files} ${host.kpackLibs} \
      ${python.sitePackages} ${libraries} ${lib.escapeShellArgs devices}
  '';
  libraries = python.pkgs.toPythonModule (
    runCommand "rocm-sdk-python${python.pythonVersion}-${host.version}"
      {
        passthru = {
          inherit host devices;
          inherit (host) wheels version;
          optional-dependencies.devel = [ devel ];
        };
      }
      (tree "libraries" "${host}" "-")
  );
  devel = python.pkgs.buildPythonPackage {
    pname = "rocm-sdk-devel";
    inherit (host) version;
    format = "other";
    dontUnpack = true;
    dependencies = [ libraries ];
    dontStrip = true;
    dontPatchELF = true;
    dontWrapPythonPrograms = true;
    # Symlinks of rocm-sdk-devel that do not resolve in TheRock's package
    # either, such as those to the sanitizer runtimes of clang.
    dontCheckForBrokenSymlinks = true;
    installPhase = ''
      runHook preInstall
      ${tree "devel" "${host.devel}" "${libraries}"}
      runHook postInstall
    '';
  };
in
libraries
