# SPDX-License-Identifier: MIT
#
# The host compilers that the ROCn package set builds TheRock with, by
# the `name` of pkgs/default.nix's `compiler` argument, and the files of
# this repository that a build with each takes: `prebuilt`, the script
# that sets up an artifact build and checks the version of g++,
# `patchDirs`, the directories of the patches applied to the sources, and
# `wheelEnv`, the environment script of the Python wheel builds, which
# checks it too, and `tritonPatches`, the patches applied to the source of
# triton.
{
  # GCC 13.3, the host compiler of TheRock's CI image.
  gcc13_3 = {
    prebuilt = ./prebuilt.sh;
    patchDirs = [ ../patches ];
    wheelEnv = ./pytorch/build-wheel-env.sh;
    tritonPatches = [ ];
  };
}
