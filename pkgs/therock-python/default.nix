# SPDX-License-Identifier: MIT
#
# The Python environment of TheRock's build tools: TheRock's
# requirements.txt, copied into sources/ by rocn-update, built by
# pip-purifier from locks/pip.json. The source holds only the
# requirements file, at the path the lock run read it from.
{
  lib,
  pip-purifier,
  python3,
  # sources/requirements.txt and locks/pip.json.
  requirements,
  lockFile,
}:
(pip-purifier.buildPipProject {
  src = lib.fileset.toSource {
    root = dirOf requirements;
    fileset = requirements;
  };
  inherit lockFile;
  python = python3;
}).environment
