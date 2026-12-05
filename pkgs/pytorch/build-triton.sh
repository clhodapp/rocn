# SPDX-License-Identifier: MIT
#
# Builds the triton wheel in the triton source tree, the working directory,
# into dist/, as TheRock's build_prod_wheels.py does on Linux
# (build_triton_linux): `python setup.py bdist_wheel` in the environment of
# build-wheel-env.sh. The lock run of cmake-purifier runs it to record the
# downloads of triton's setup.py, and the package runs it again with them
# replayed. ROCN_WHEEL_ENV names build-wheel-env.sh and ROCN_TRITON_SUFFIX
# the version suffix.
set -eu
# shellcheck source=build-wheel-env.sh
. "$ROCN_WHEEL_ENV"
# TheRock's checkout writes TRITON_WHEEL_VERSION_SUFFIX="" into
# build_env.json and appends its suffix; triton puts `+git<hash>` before it
# from the git checkout, which the source here does not have, so the
# suffix carries the hash.
export TRITON_WHEEL_VERSION_SUFFIX=$ROCN_TRITON_SUFFIX
# triton keeps its downloads and caches under TRITON_HOME, by default the
# home directory, which the Nix build does not have.
export TRITON_HOME=$PWD/.triton-home
rm -rf dist
python setup.py bdist_wheel
