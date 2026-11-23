# SPDX-License-Identifier: MIT
#
# The Python environment of TheRock's build tools: TheRock's
# requirements.txt, copied into python/ by rocn-update, built by
# pip-purifier from python/pip-purifier.lock.json. The source holds only
# the requirements file, at the path the lock run read it from.
{
  lib,
  pip-purifier,
  python3,
}:
(pip-purifier.buildPipProject {
  src = lib.fileset.toSource {
    root = ../../python;
    fileset = ../../python/requirements.txt;
  };
  lockFile = ../../python/pip-purifier.lock.json;
  python = python3;
}).environment
