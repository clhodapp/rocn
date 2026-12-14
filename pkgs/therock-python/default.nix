# SPDX-License-Identifier: MIT
#
# The Python environment of TheRock's build tools: TheRock's
# requirements.txt, copied into sources/ by rocn-update, built by
# pip-purifier from locks/pip.json. The source holds only the
# requirements file, at the path the lock run read it from. The Python is
# 3.12, the one TheRock's CI image puts on PATH
# (dockerfiles/build_manylinux_x86_64.Dockerfile, /opt/python/cp312-cp312).
{
  lib,
  pip-purifier,
  python312,
  # sources/requirements.txt and locks/pip.json.
  requirements,
  lockFile,
}:
(pip-purifier.buildPipProject {
  src = lib.fileset.toSource {
    root = dirOf requirements;
    fileset = requirements;
  };
  # The lockfile names requirements.txt, which the staleness check reads
  # from the directory of the file rather than from the filtered copy.
  inputsSrc = dirOf requirements;
  inherit lockFile;
  python = python312;
}).environment
