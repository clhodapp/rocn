# SPDX-License-Identifier: MIT
#
# CMake 3.31.12, the version of TheRock's CI image
# (dockerfiles/build_manylinux_x86_64.Dockerfile, CMAKE_VERSION). The CMake
# version decides behaviour TheRock relies on, such as the policy range
# that exported targets files set, which CMake 3.31 ends at 3.29.
#
# nixpkgs packages CMake 4, whose patches do not apply to 3.31. The other
# files here are the CMake package of nixpkgs at nixos-25.05, revision
# ac62194c3917d5f474c1a844b6fd6da2db95077d (pkgs/by-name/cm/cmake), whose
# patches and setup hook are for CMake 3.31; package.nix differs from it
# only in the version and the source.
{ callPackage }:
callPackage ./package.nix { }
