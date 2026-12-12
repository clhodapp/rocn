# SPDX-License-Identifier: MIT
#
# A polyfill overlay of a Python package set: binds the names that nixpkgs
# gives torch, triton, torchvision, torchaudio, apex, jax and jaxlib to the
# packages of `rocn` (default.nix), which must be applied before it, so
# that the other packages of the set that depend on them, such as
# transformers, build against ROCn's builds of them. It shadows nixpkgs'
# packages of those names; a set that does not need them under those
# names leaves it out. For a Python older than 3.12, which ROCn's JAX does
# not support, jax and jaxlib keep nixpkgs' packages.
final: prev:
let
  # The names of an overlay cannot depend on the packages of final, so
  # they depend on the Python version alone.
  hasJax = builtins.compareVersions prev.python.pythonVersion "3.12" >= 0;
  names = [
    "torch"
    "triton"
    "torchvision"
    "torchaudio"
    "apex"
  ]
  ++ (
    if hasJax then
      [
        "jax"
        "jaxlib"
      ]
    else
      [ ]
  );
in
builtins.listToAttrs (
  map (name: {
    inherit name;
    value = final.rocn.${name};
  }) names
)
