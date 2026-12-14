# SPDX-License-Identifier: MIT
#
# A polyfill overlay of a Python package set: binds the names that nixpkgs
# gives torch, triton, torchvision, torchaudio, apex, jax and jaxlib to the
# packages of `rocn` (default.nix), which must be applied before it, so
# that the other packages of the set that require them, such as
# accelerate and flax, build against ROCn's builds of them. It shadows nixpkgs'
# packages of those names; a set that does not need them under those
# names leaves it out. On a set of a Python that ROCn lacks builds for,
# these names throw when they are evaluated, as the packages of `rocn` do.
final: prev:
let
  names = [
    "torch"
    "triton"
    "torchvision"
    "torchaudio"
    "apex"
    "jax"
    "jaxlib"
  ];
in
builtins.listToAttrs (
  map (name: {
    inherit name;
    value = final.rocn.${name};
  }) names
)
