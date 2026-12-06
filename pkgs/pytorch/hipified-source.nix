# SPDX-License-Identifier: MIT
#
# The torch source after hipify, which rewrites its CUDA sources for HIP.
# TheRock's checkout runs tools/amd_build/build_amd.py in the source tree
# (external-builds/pytorch/repo_management.py, do_hipify), before the
# build.
{
  runCommand,
  # The torch source (releases.nix).
  src,
  # torch's Python build environment.
  python,
}:
runCommand "pytorch-hipified-source" { nativeBuildInputs = [ python ]; } ''
  cp -r ${src} $out
  chmod -R u+w $out
  cd $out
  python tools/amd_build/build_amd.py
''
