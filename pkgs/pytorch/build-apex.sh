# SPDX-License-Identifier: MIT
#
# Builds the apex wheel in its source tree, the working directory, into
# dist/, as TheRock's build_prod_wheels.py does on Linux (do_build_apex),
# with its C++ and GPU extensions, against the installed torch.
# ROCN_WHEEL_ENV names build-wheel-env.sh and ROCN_BUILD_VERSION the
# version.
set -eu
# shellcheck source=build-wheel-env.sh
. "$ROCN_WHEEL_ENV"
export BUILD_VERSION=$ROCN_BUILD_VERSION
export BUILD_NUMBER=1
rm -rf dist
python -m build --wheel --no-isolation -C--build-option=--cpp_ext -C--build-option=--cuda_ext
