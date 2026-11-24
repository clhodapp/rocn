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
    [ -d "$artifact" ] || continue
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

# The clang that TheRock builds has no Nix wrapper. A config file beside
# it, named for the target, gives it the GCC prefix of glibc and GCC
# (pkgs/gcc-prefix): in the LLVM build tree, for the runtimes that clang
# builds, and in the amd-llvm stage, for the builds that use that stage.
# LLVM takes its default target from the host it detects, whose vendor
# field is `unknown` in one environment and `pc` in another, and clang
# looks the file up by the exact target name, so the file goes under
# each name in ROCN_TRIPLES.
if [ -n "${ROCN_GCC_PREFIX:-}" ]; then
  for dir in "$build/compiler/amd-llvm/build/bin" "$build/compiler/amd-llvm/stage/lib/llvm/bin"; do
    mkdir -p "$dir"
    for triple in $ROCN_TRIPLES; do
      # The programs clang links, some of which the build runs, get the
      # dynamic loader of the store and a run path to the libraries of
      # the prefix, in place of /lib64/ld-linux-x86-64.so.2.
      printf -- '--gcc-toolchain=%s\n-Wl,--dynamic-linker=%s\n-Wl,-rpath,%s/lib\n' \
        "$ROCN_GCC_PREFIX" "$ROCN_DYNAMIC_LINKER" "$ROCN_GCC_PREFIX" >"$dir/$triple.cfg"
      # A run path to each library directory of the build inputs, as the
      # linker wrapper of nixpkgs gives its compilers: TheRock's
      # sub-builds pass no LDFLAGS to the link, and some run the programs
      # they link, such as rocRoller's GPUArchitectureGenerator.
      IFS=: read -ra libdirs <<<"${LIBRARY_PATH:-}"
      for libdir in "${libdirs[@]}"; do
        if [ -n "$libdir" ]; then printf -- '-Wl,-rpath,%s\n' "$libdir" >>"$dir/$triple.cfg"; fi
      done
    done
  done
fi
