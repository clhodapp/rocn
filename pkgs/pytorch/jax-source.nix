# SPDX-License-Identifier: MIT
#
# The source of the JAX ROCm plugin and PJRT wheels as TheRock 10.2.0
# built them for JAX 0.11.2: AMD's fork ROCm/jax at the commit that AMD's
# jax_rocm10_plugin 0.11.2+rocm10.2.0 wheels record in version.py. It is
# on the rocm-jaxlib-v0.11.2 branch, which TheRock's release matrix
# names (build_tools/github_actions/configure_jax_release_matrix.py).
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "ROCm";
  repo = "jax";
  rev = "999f1a3a3aeb946664788c957d7041d6b902a8f5";
  hash = "sha256-y6zcVO3fbK9PgvcbMP9VevVXjdnpAqbTLrWO8WTRnEg=";
}
