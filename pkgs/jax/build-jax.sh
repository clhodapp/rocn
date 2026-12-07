# SPDX-License-Identifier: MIT
#
# Builds the jax_rocm<major>_plugin and jax_rocm<major>_pjrt wheels of
# ROCm/jax into dist/, as TheRock's multi_arch_build_linux_jax_wheels.yml
# builds them: build/build.py with the rocm_release_wheel configuration,
# against TheRock's Python packages of ROCm (ROCN_ROCM_ROOT).
#
# Bazel downloads its toolchains (an LLVM, a sysroot and a CPython built
# for other distributions) and the build's sources. The build first runs
# Bazel's analysis, which downloads them, then gives the downloaded
# programs the dynamic loader and libraries of the Nix build and their
# scripts interpreters in the store (patch-prebuilt.sh), then builds.
set -euo pipefail

: "${ROCN_ROCM_ROOT:?}" "${ROCN_ROCM_ARCH:?}" "${ROCN_PYTHON_VERSION:?}"
: "${ROCN_JAX_COMMIT:?}" "${ROCN_VERSION_SUFFIX:?}" "${ROCN_PATCH_PREBUILT:?}"
: "${ROCN_DYNAMIC_LINKER:?}"
jobs=${MAX_JOBS:-16}

export HOME=$PWD/.home
mkdir -p "$HOME"
root=$PWD/.bazel-root

# Bazel downloads through Java, which trusts the certificate authority of
# the download proxy (SSL_CERT_FILE) through a truststore.
startup=(--output_user_root="$root" --bazelrc=build/rocm/rocm.bazelrc)
if [ -n "${SSL_CERT_FILE:-}" ]; then
  rm -f .truststore
  keytool -importcert -noprompt -alias download-proxy -file "$SSL_CERT_FILE" \
    -keystore "$PWD/.truststore" -storepass changeit >/dev/null
  startup+=(
    --host_jvm_args=-Djavax.net.ssl.trustStore="$PWD/.truststore"
    --host_jvm_args=-Djavax.net.ssl.trustStorePassword=changeit
  )
fi

# The workspace's downloader configuration sends GitHub and PyPI downloads
# to mirrors first; the build downloads from the origins.
: >"$PWD/.downloader.cfg"

options=(
  --config=rocm_release_wheel
  --repo_env=ROCM_PATH="$ROCN_ROCM_ROOT"
  --repo_env=ML_WHEEL_TYPE=release
  --repo_env=ML_WHEEL_VERSION_SUFFIX="$ROCN_VERSION_SUFFIX"
  --repo_env=TF_ROCM_AMDGPU_TARGETS="$ROCN_ROCM_ARCH"
  # The ROCm clang of the SDK reads ROCn's <triple>-clang.cfg, whose
  # --gcc-toolchain adds headers outside the hermetic toolchain that
  # rocm_clang_hermetic declares.
  --action_env=CLANG_NO_DEFAULT_CONFIG=1
  --host_action_env=CLANG_NO_DEFAULT_CONFIG=1
  --host_linkopt=-Wl,--dynamic-linker="$ROCN_DYNAMIC_LINKER"
  --//jaxlib/tools:jaxlib_git_hash="$ROCN_JAX_COMMIT"
  --downloader_config="$PWD/.downloader.cfg"
  --jobs="$jobs"
  --spawn_strategy=local
)
# The programs the build links and runs, such as LLVM's tblgen, load
# libstdc++ and zlib from the store.
IFS=: read -ra prebuilt_libs <<<"${ROCN_PREBUILT_LIBS:-}"
for libdir in "${prebuilt_libs[@]}"; do
  options+=(--host_linkopt=-Wl,-rpath,"$libdir")
done
bazel_options=()
for o in "${options[@]}"; do bazel_options+=(--bazel_options="$o"); done

# build.py writes .jax_configure.bazelrc, which the workspace's .bazelrc
# imports, with the flags of the build.
python build/build.py build \
  --configure_only \
  --wheels=jax-rocm-plugin,jax-rocm-pjrt \
  --python_version="$ROCN_PYTHON_VERSION" \
  --rocm_amdgpu_targets="$ROCN_ROCM_ARCH" \
  --bazel_path="$(command -v bazel)" \
  "${bazel_options[@]}"

targets=(//jaxlib/tools:jax_rocm_plugin_wheel //jaxlib/tools:jax_rocm_pjrt_wheel)
# Some repositories run downloaded programs as Bazel sets them up, such as
# rules_python, which runs the CPython it downloaded. The analysis runs
# until it passes, and after each run the downloaded programs are
# patched; a repository that completed keeps its patched files, and one
# that failed runs again against them.
external=$(bazel "${startup[@]}" info output_base)/external
# The CPython comes first: rules_python sets up its Python packages
# differently when the interpreter fails to run.
bazel "${startup[@]}" fetch \
  --repo="@@rules_python++python+python_${ROCN_PYTHON_VERSION//./_}_x86_64-unknown-linux-gnu"
bash "$ROCN_PATCH_PREBUILT" "$external"
analyzed=
for run in 1 2 3 4; do
  if bazel "${startup[@]}" build --nobuild --keep_going "${targets[@]}"; then
    analyzed=1
  fi
  bash "$ROCN_PATCH_PREBUILT" "$external"
  [ -z "$analyzed" ] || break
done
[ -n "$analyzed" ] || { echo "build-jax.sh: the analysis failed $run times" >&2; exit 1; }
[ -z "${ROCN_FETCH_ONLY:-}" ] || exit 0

bazel "${startup[@]}" build "${targets[@]}"
mkdir -p dist
find -L bazel-bin/jaxlib/tools -name '*.whl' -exec cp {} dist/ \;
bazel "${startup[@]}" shutdown
ls dist
