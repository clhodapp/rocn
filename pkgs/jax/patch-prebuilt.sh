# SPDX-License-Identifier: MIT
#
# patch-prebuilt.sh <directory>: gives the programs and libraries that
# Bazel downloaded into <directory>, its external repositories, the
# dynamic loader of the Nix build and run paths to the libraries they
# need, from the repositories themselves and ROCN_PREBUILT_LIBS, and gives
# their scripts interpreters in the store in place of /usr/bin/env and
# /bin/bash, which the Nix sandbox does not have. A sysroot is left as it
# is: its libraries are inputs of the links, not programs.
set -euo pipefail
external=$1

mapfile -d '' repos < <(find "$external" -mindepth 1 -maxdepth 1 -type d \
  ! -iname '*sysroot*' -print0)
[ "${#repos[@]}" -gt 0 ] || exit 0

# The library directories of the downloaded repositories themselves.
mapfile -t libdirs < <(find "${repos[@]}" -type f -name '*.so*' -printf '%h\n' | sort -u)
IFS=: read -ra extra <<<"${ROCN_PREBUILT_LIBS:-}"

auto-patchelf --ignore-missing '*' --paths "${repos[@]}" \
  --libs "${libdirs[@]}" "${extra[@]}" >/dev/null

# Each script whose first line names /usr/bin/env or /bin/bash gets the
# interpreter of the same name on PATH.
find "${repos[@]}" -type f -size -4M -print0 |
  while IFS= read -r -d '' f; do
    IFS= read -r first <"$f" 2>/dev/null || continue
    case "$first" in
    '#!/usr/bin/env '*) prog=${first#'#!/usr/bin/env '} ;;
    '#!/bin/bash'*) prog=bash${first#'#!/bin/bash'} ;;
    *) continue ;;
    esac
    name=${prog%% *}
    rest=${prog#"$name"}
    if path=$(command -v "$name"); then
      sed -i "1s|.*|#!$path$rest|" "$f"
    fi
  done

# The launcher of rules_python's Python binaries runs the interpreter
# through `env`, and an action that Bazel runs with an empty environment
# finds no `env` on PATH, so the launcher falls back to /usr/bin/env.
find "${repos[@]}" -type f -name stage1_bootstrap_template.sh -print0 |
  xargs -0 -r sed -i "s|ENV_CMD=\"/usr/bin/env\"|ENV_CMD=\"$(command -v env)\"|"
