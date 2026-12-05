# SPDX-License-Identifier: MIT
#
# Downloads the prebuilt programs triton's build runs and ships, into the
# cache under TRITON_HOME that build-triton.sh uses, with the commands of
# triton's python/build_helpers.py that triton's CMake and setup.py run:
# its LLVM and json, then NVIDIA's tools. build-triton.sh then finds them
# downloaded. The package runs it before build-triton.sh, so that
# autoPatchelf can give the programs the dynamic loader and libraries of
# the Nix build in between; the downloads are the ones the lock run of
# build-triton.sh recorded.
set -eu
export TRITON_HOME=$PWD/.triton-home
cache=$TRITON_HOME/.triton
python python/build_helpers.py write_thirdparty_cmake_vars --triton-cache-path "$cache" \
  --output "$PWD/.triton-deps.cmake" --packages llvm json
python python/build_helpers.py download_and_copy_dependencies --triton-cache-path "$cache"
