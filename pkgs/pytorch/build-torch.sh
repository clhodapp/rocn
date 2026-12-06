# SPDX-License-Identifier: MIT
#
# Builds the torch wheel in the hipified torch source tree, the working
# directory, into dist/, as TheRock's build_prod_wheels.py does on Linux
# (do_build_pytorch): `python -m build --wheel --no-isolation` in the
# environment of build-wheel-env.sh, with the torch settings it adds. The
# lock run of cmake-purifier runs it to record the downloads of torch's
# CMake, aotriton's among them, and the package runs it again with them
# replayed.
#
# ROCN_WHEEL_ENV names build-wheel-env.sh, ROCN_ROCM_INIT rocm-init.py,
# ROCN_THEROCK_WHEELS TheRock's build_prod_wheels.py, ROCN_TORCH_VERSION
# the version, and ROCN_TRITON_REQUIREMENT the triton the wheel requires.
set -eu
# shellcheck source=build-wheel-env.sh
. "$ROCN_WHEEL_ENV"
export USE_ROCM=ON
export USE_CUDA=OFF
export USE_MPI=OFF
export USE_NUMA=OFF
export PYTORCH_BUILD_VERSION=$ROCN_TORCH_VERSION
export PYTORCH_BUILD_NUMBER=1
export PYTORCH_EXTRA_INSTALL_REQUIREMENTS="rocm[libraries]==$(python -m rocm_sdk version)|$ROCN_TRITON_REQUIREMENT"
python "$ROCN_ROCM_INIT" "$ROCN_THEROCK_WHEELS" >torch/_rocm_init.py
# Flash attention and memory-efficient attention, through aotriton, when
# a target is one that aotriton supports and triton is built.
attention=OFF
IFS=';' read -ra archs <<<"$PYTORCH_ROCM_ARCH"
for arch in "${archs[@]}"; do
  case $arch in
    gfx90a* | gfx942* | gfx950* | gfx11* | gfx12*) attention=ON ;;
  esac
done
export USE_FLASH_ATTENTION=$attention
export USE_MEM_EFF_ATTENTION=$attention
sysdeps=$rocm_root/lib/rocm_sysdeps
export CXXFLAGS="$CXXFLAGS-I$sysdeps/include -I$rocm_root/include/roctracer "
export LDFLAGS="${LDFLAGS:-}-L$sysdeps/lib "
export PKG_CONFIG_PATH=$sysdeps/lib/pkgconfig
# TheRock sets LD_LIBRARY_PATH to the bundled system libraries alone; its
# CI image has the C++ runtime that prebuilt programs such as numpy's
# wheels load in its system directories, which ROCN_SYSTEM_LIBRARY_PATH
# names here.
export LD_LIBRARY_PATH=$sysdeps/lib${ROCN_SYSTEM_LIBRARY_PATH:+:$ROCN_SYSTEM_LIBRARY_PATH}
rm -rf dist
python -m build --wheel --no-isolation
