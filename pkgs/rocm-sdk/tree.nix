# SPDX-License-Identifier: MIT
#
# TheRock's Python packages of ROCm installed for one Python and a set of
# GPU targets, as `pip install rocm[libraries,devel]` with the device
# extra of each target installs them: a tree of symlinks to a host
# install (rocm-sdk with hostOnly) and to the device package of each
# target (device.nix), with a copy of each file of the host install's
# kpackLibs output (split-kpack.py). The copies are reflinks on a file
# system that has them.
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
in
python.pkgs.toPythonModule (
  runCommand "rocm-sdk-python${python.pythonVersion}-${host.version}"
    {
      nativeBuildInputs = [ python3 ];
      passthru = {
        inherit host devices;
        inherit (host) wheels version;
      };
    }
    ''
      python3 ${./tree.py} $out ${host} ${host.kpackLibs} ${python.sitePackages} \
        ${lib.escapeShellArgs devices}
    ''
)
