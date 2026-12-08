# SPDX-License-Identifier: MIT
#
# The host compilers that the ROCn package set builds TheRock with, by
# the `name` of pkgs/default.nix's `compiler` argument, and the files of
# this repository that a build with each takes: `prebuilt`, the script
# that sets up an artifact build and checks the version of g++, and
# `patchDirs`, the directories of the patches applied to the sources.
{
  # GCC 13.3, the host compiler of TheRock's CI image.
  gcc13_3 = {
    prebuilt = ./prebuilt.sh;
    patchDirs = [ ../patches ];
  };
  # GCC 16, experimental. TheRock 10.2.0 builds with GCC 16.2 with the
  # patches of patches-gcc16 added to those of patches. gcc16/prebuilt.sh
  # is prebuilt.sh with its version check for GCC 16.
  gcc16 = {
    prebuilt = ./gcc16/prebuilt.sh;
    patchDirs = [
      ../patches
      ../patches-gcc16
    ];
  };
}
