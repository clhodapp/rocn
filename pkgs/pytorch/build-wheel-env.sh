# SPDX-License-Identifier: MIT
#
# Sourced by the build scripts of the PyTorch wheels: the environment that
# TheRock's external-builds/pytorch/build_prod_wheels.py gives every wheel
# build on Linux (_setup_common_build_env), with ROCm from TheRock's Python
# packages, which `python -m rocm_sdk` locates. ROCN_ROCM_ARCH names the
# GPU targets (PYTORCH_ROCM_ARCH); when it is empty, they are the targets
# of the installed packages, as build_prod_wheels.py takes them from
# `rocm-sdk targets` when no list is given.

# The host compiler of TheRock's CI image, GCC 13.3, as prebuilt.sh checks
# for the artifacts.
case "$(g++ -dumpfullversion)" in
  13.3.*) ;;
  *)
    echo "build-wheel-env.sh: g++ is $(command -v g++), version $(g++ -dumpfullversion); the build needs GCC 13.3" >&2
    exit 1
    ;;
esac

rocm_root=$(python -m rocm_sdk path --root)
export PYTHONUTF8=1
# The parallel compile jobs of triton's and torch's builds, which default
# to twice the CPU count; the C++ files that include MLIR take several
# gigabytes each. The job count does not change what they build.
export MAX_JOBS=${MAX_JOBS:-16}
export CMAKE_PREFIX_PATH
CMAKE_PREFIX_PATH=$(python -m rocm_sdk path --cmake)
export ROCM_HOME=$rocm_root
export ROCM_PATH=$rocm_root
export PYTORCH_ROCM_ARCH=${ROCN_ROCM_ARCH:-$(python -m rocm_sdk targets)}
export USE_KINETO=ON
PATH=$(python -m rocm_sdk path --bin):$PATH
export USE_GLOO=ON
# TheRock sets this for every build once triton is checked out, so that
# triton finds the LLVM bundled with it rather than the LLVM of ROCm.
export TRITON_APPEND_CMAKE_ARGS=-DCMAKE_FIND_USE_CMAKE_ENVIRONMENT_PATH=FALSE
export CXXFLAGS=" -Wno-error=maybe-uninitialized -Wno-error=uninitialized -Wno-error=restrict "
export CPPFLAGS=" -Wno-error=maybe-uninitialized -Wno-error=uninitialized -Wno-error=restrict "
if [ -d "$rocm_root/lib/llvm/amdgcn/bitcode" ]; then
  export HIP_DEVICE_LIB_PATH=$rocm_root/lib/llvm/amdgcn/bitcode
fi
if [ -d "$rocm_root/lib/host-math" ]; then
  export BLAS=OpenBLAS
  export OpenBLAS_HOME=$rocm_root/lib/host-math
  export OpenBLAS_LIB_NAME=rocm-openblas
fi
