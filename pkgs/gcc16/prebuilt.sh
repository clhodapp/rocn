# SPDX-License-Identifier: MIT
#
# prebuilt.sh <build dir> <artifact output or stage output>...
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

# The host compiler is GCC 13.3, the compiler of TheRock's CI image
# (pkgs/therock-toolchain). A build input that propagates another
# compiler onto PATH would replace it in every sub-project, so a build
# with any other g++ stops here.
case "$(g++ -dumpfullversion)" in
  16.*) ;;
  *)
    echo "prebuilt.sh: g++ is $(command -v g++), version $(g++ -dumpfullversion); the GCC 16 experiment needs GCC 16" >&2
    exit 1
    ;;
esac
# The patchelf of TheRock's CI image (pkgs/therock-patchelf).
case "$(patchelf --version)" in
  "patchelf 0.18.0+therock."*) ;;
  *)
    echo "prebuilt.sh: patchelf is $(command -v patchelf), $(patchelf --version); the build needs TheRock's patchelf" >&2
    exit 1
    ;;
esac

build=$1
shift
mkdir -p "$build"
for dep in "$@"; do
  # The `stage` output of an artifact of the same build stage
  # (stage-rest.py): the files of its stage directories that the artifact
  # leaves out, at their paths in the build tree.
  if [ -d "$dep/tree" ]; then
    cp -r "$dep/tree"/. "$build"/
    chmod -R u+w "$build"
    continue
  fi
  # The artifact target of a prebuilt sub-project, which TheRock's CI
  # builds with the rest of the tree, flattens the artifact into
  # dist/rocm, where a later sub-project finds it through ROCM_PATH, as
  # rocprofiler-sdk finds amdclang++ and HIP for its test kernels. ROCn
  # builds the target of one artifact, so the flatten is done here, with
  # TheRock's fileset_tool.py.
  dirs=()
  for artifact in "$dep"/artifacts/*; do
    if [ -d "$artifact" ]; then dirs+=("$artifact"); fi
  done
  if [ ${#dirs[@]} -gt 0 ]; then
    python3 "$ROCN_FILESET_TOOL" artifact-flatten -o "$build/dist/rocm" "${dirs[@]}"
  fi
  for artifact in "${dirs[@]}"; do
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
# Clang looks the file up by the exact target name, which -m32 makes
# i386 or i686, so the file goes under each name in ROCN_TRIPLES.
#
# clang and clang++ also search the glibc headers of the prefix last, for
# every target, as /usr/include is on a distribution. compiler-rt builds
# its i386 builtins only if `#include <limits.h>` compiles with -m32,
# which on TheRock's CI image fails on the missing gnu/stubs-32.h; the
# prefix has no 32-bit glibc either. That flag goes in the files clang
# reads first for each driver, <triple>-<driver>.cfg, since flang reads
# <triple>.cfg and does not take -idirafter.
if [ -n "${ROCN_GCC_PREFIX:-}" ]; then
  for dir in "$build/compiler/amd-llvm/build/bin" "$build/compiler/amd-llvm/stage/lib/llvm/bin"; do
    mkdir -p "$dir"
    for triple in $ROCN_TRIPLES; do
      # The programs clang links, some of which the build runs, get the
      # dynamic loader of the store, in place of
      # /lib64/ld-linux-x86-64.so.2, and a run path to glibc and to the
      # shared libstdc++ (ROCN_RUNTIME_LIBDIRS, from pkgs/gcc-prefix).
      printf -- '--gcc-toolchain=%s\n-Wl,--dynamic-linker=%s\n' \
        "$ROCN_GCC_PREFIX" "$ROCN_DYNAMIC_LINKER" >"$dir/$triple.cfg"
      IFS=: read -ra runtimedirs <<<"$ROCN_RUNTIME_LIBDIRS"
      for libdir in "${runtimedirs[@]}"; do
        printf -- '-Wl,-rpath,%s\n' "$libdir" >>"$dir/$triple.cfg"
      done
      # A run path to each library directory of the build inputs, as the
      # linker wrapper of nixpkgs gives its compilers: TheRock's
      # sub-builds pass no LDFLAGS to the link, and some run the programs
      # they link, such as rocRoller's GPUArchitectureGenerator.
      IFS=: read -ra libdirs <<<"${LIBRARY_PATH:-}"
      for libdir in "${libdirs[@]}"; do
        if [ -n "$libdir" ]; then printf -- '-Wl,-rpath,%s\n' "$libdir" >>"$dir/$triple.cfg"; fi
      done
      for driver in clang clang++ clang-cpp; do
        { cat "$dir/$triple.cfg"; printf -- '-idirafter\n%s/include\n' "$ROCN_GCC_PREFIX"; } >"$dir/$triple-$driver.cfg"
      done
    done
  done
fi
