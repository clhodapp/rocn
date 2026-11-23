# SPDX-License-Identifier: MIT
#
# prebuilt.sh <build dir> <artifact output>...
#
# Fills a TheRock build directory with built artifacts before the
# configure: copies each artifact directory of each output, which holds
# paths of the build tree, into the build directory, and puts a
# `<stage dir>.prebuilt` file beside each stage directory its
# artifact_manifest.txt names, which tells TheRock to take that
# sub-project as built (cmake/therock_subproject.cmake). The sandbox build
# runs it in preConfigure, and `rocn-lock` passes it to
# `cmake-purifier lock --pre-configure`, so both configure the same tree.
set -euo pipefail
# An artifact may hold no directories.
shopt -s nullglob
build=$1
shift
mkdir -p "$build"
for dep in "$@"; do
  for artifact in "$dep"/artifacts/*; do
    cp -r "$artifact"/. "$build"/
    chmod -R u+w "$build"
    while IFS= read -r stage; do
      if [ -n "$stage" ]; then
        # A component may hold no files of a stage it lists.
        mkdir -p "$build/$stage"
        touch "$build/$stage.prebuilt"
      fi
    done <"$artifact/artifact_manifest.txt"
  done
done
rm -f "$build/artifact_manifest.txt"
