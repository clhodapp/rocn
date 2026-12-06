# SPDX-License-Identifier: MIT
#
# Builds the torchaudio wheel in its source tree, the working directory,
# into dist/, as TheRock's build_prod_wheels.py does on Linux
# (do_build_pytorch_audio), against the installed torch. ROCN_WHEEL_ENV
# names build-wheel-env.sh and ROCN_BUILD_VERSION the version.
set -eu
# shellcheck source=build-wheel-env.sh
. "$ROCN_WHEEL_ENV"
export BUILD_VERSION=$ROCN_BUILD_VERSION
export BUILD_NUMBER=1
export USE_ROCM=1
export USE_CUDA=0
export USE_FFMPEG=1
export USE_OPENMP=1
export BUILD_SOX=0
rm -rf dist
python setup.py bdist_wheel
