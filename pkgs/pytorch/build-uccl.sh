# SPDX-License-Identifier: MIT
#
# Builds the UCCL wheel in its source tree, the working directory, into
# dist/, as UCCL's build_inner.sh does for `build.sh therock all`, which
# TheRock's external-builds/uccl runs in a container: the RCCL network
# plugin (collective/rdma), the p2p module, the EP module (ep/, a torch
# extension), _rocm_init.py, then the wheel, named with UCCL's local
# version for TheRock. The container's `auditwheel repair`, which copies
# the system libraries into the wheel, is left out; the libraries come
# from the store here. The wheel builds without isolation, with UCCL's
# build requirements and torch installed. ROCN_WHEEL_ENV names
# build-wheel-env.sh.
set -eu
# shellcheck source=build-wheel-env.sh
. "$ROCN_WHEEL_ENV"
rocm_version=$(python -m rocm_sdk version)
python_lib=$(python -c 'import sysconfig; print(sysconfig.get_config_var("LIBDIR"))')

# build_inner.sh's rename_to_abi3: nanobind builds the modules for the
# stable ABI of Python 3.12 and later.
rename_to_abi3() {
  for f in "$1"/*.cpython-*.so; do
    if [ -f "$f" ]; then mv "$f" "$(echo "$f" | sed 's/\.cpython-[^.]*-[^.]*-[^.]*\.so/.abi3.so/')"; fi
  done
}

# ccl_rdma: rccl's CMake writes the nccl.h that the plugin includes; the
# configure is run for that header alone, and may fail past it. Before
# the header, it finds rocm_smi, which requires libdrm through
# pkg-config; libdrm.pc is among ROCm's bundled system libraries, where
# TheRock's torch build points PKG_CONFIG_PATH too.
export PKG_CONFIG_PATH=$rocm_root/lib/rocm_sysdeps/lib/pkgconfig
if [ ! -f thirdparty/rccl/build/release/include/nccl.h ]; then
  (cd thirdparty/rccl &&
    CXX=hipcc cmake -B build/release -S . -DCMAKE_EXPORT_COMPILE_COMMANDS=OFF \
      -DCMAKE_PREFIX_PATH="$CMAKE_PREFIX_PATH" -DROCM_PATH="$rocm_root" -DHIP_PLATFORM=amd ||
    true)
fi
test -f thirdparty/rccl/build/release/include/nccl.h
(cd collective/rdma &&
  make clean -f Makefile.therock &&
  make -j"$MAX_JOBS" -f Makefile.therock HIP_HOME="$rocm_root" CONDA_LIB_HOME="$python_lib")
mkdir -p uccl/lib
cp collective/rdma/librccl-net-uccl.so uccl/lib/

# p2p
(cd p2p &&
  make clean -f Makefile.therock &&
  make -j"$MAX_JOBS" -f Makefile.therock HIP_HOME="$rocm_root" CONDA_LIB_HOME="$python_lib")
cp p2p/libuccl_p2p.so uccl/lib/
cp p2p/p2p.*.so p2p/utils.py uccl/
rename_to_abi3 uccl

# ep: ROCm's root as HIP_HOME, ROCM_HOME and ROCM_PATH, as build_inner.sh
# gives ep/setup.py for TheRock. ep/setup.py takes the GPU targets from
# PYTORCH_ROCM_ARCH, separated by commas, which build-wheel-env.sh sets
# for the other wheels, separated by semicolons; the container sets none,
# and ep/setup.py then builds for gfx942.
(cd ep &&
  rm -rf build &&
  PYTORCH_ROCM_ARCH=${PYTORCH_ROCM_ARCH//;/,} \
    HIP_HOME=$rocm_root ROCM_HOME=$rocm_root ROCM_PATH=$rocm_root USE_INTEL_RDMA_NIC=0 USE_DMABUF=0 \
    python setup.py build)
shopt -s globstar
cp ep/build/**/*.so uccl/
rename_to_abi3 uccl

cat >uccl/_rocm_init.py <<EOF

def initialize():
  import rocm_sdk
  rocm_sdk.initialize_process(preload_shortnames=[
    "amd_comgr",
    "amdhip64",
    "roctx64",
    "hiprtc",
    "hipblas",
    "hipfft",
    "hiprand",
    "hipsparse",
    "hipsolver",
    "rccl",
    "hipblaslt",
    "miopen",
  ],
  check_version="$rocm_version")

EOF
sed -i "s/\"rocm\": \[\],/\"rocm\": \[\"rocm\[libraries\]==$rocm_version\"\, \"torch\", \"numpy\"],/;" setup.py
rm -rf dist
python -m build --no-isolation

# UCCL's local version for TheRock, in the wheel's file name, as
# build_inner.sh renames it.
for wheel in dist/uccl*.whl; do
  base=$(basename "$wheel")
  if [[ $base =~ ^(uccl[^-]*-)([^-]+)-([^-]+-[^-]+-.+)(\.whl)$ ]]; then
    mv "$wheel" "dist/${BASH_REMATCH[1]}${BASH_REMATCH[2]}+rocm$rocm_version-${BASH_REMATCH[3]}${BASH_REMATCH[4]}"
  fi
done
rm -f dist/*.tar.gz
