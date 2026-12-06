# SPDX-License-Identifier: MIT
#
# Builds the torchvision wheel in its source tree, the working directory,
# into dist/, as TheRock's build_prod_wheels.py does on Linux
# (do_build_pytorch_vision), against the installed torch. ROCN_WHEEL_ENV
# names build-wheel-env.sh and ROCN_BUILD_VERSION the version.
set -eu
# shellcheck source=build-wheel-env.sh
. "$ROCN_WHEEL_ENV"
export BUILD_VERSION=$ROCN_BUILD_VERSION
export VERSION_NAME=$ROCN_BUILD_VERSION
export BUILD_NUMBER=1
PYTORCH_VERSION=$(python -c 'import importlib.metadata as m; print(m.version("torch"))')
export PYTORCH_VERSION
export FORCE_CUDA=1
export TORCHVISION_USE_NVJPEG=0
export TORCHVISION_USE_VIDEO_CODEC=0
rm -rf dist
python setup.py bdist_wheel
