# SPDX-License-Identifier: MIT
#
# Wheels installed into a site-packages directory for a Python of nixpkgs,
# without their dependencies, as TheRock's build_prod_wheels.py installs
# torch and triton before it builds the wheels that build against them.
{
  lib,
  runCommand,
  python,
  wheels,
}:
runCommand "installed-wheels"
  {
    nativeBuildInputs = [
      python
      python.pkgs.pip
    ];
  }
  ''
    python -m pip install --no-index --no-deps --no-compile --prefix $out \
      ${lib.concatMapStringsSep " " (w: "${w}/*.whl") wheels}
  ''
