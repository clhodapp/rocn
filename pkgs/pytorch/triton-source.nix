# SPDX-License-Identifier: MIT
#
# The source of triton as TheRock 10.2.0 built it for torch 2.15.0: AMD's
# fork ROCm/triton at the commit that torch's
# .ci/docker/ci_commit_pins/triton.txt names, which AMD's triton
# 3.9.0+git0a6e13e6.rocm10.2.0 wheels carry in their version.
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "ROCm";
  repo = "triton";
  rev = "0a6e13e6e31f18fa75a17ac72dee0dd1bcb507b8";
  hash = "sha256-IHip2Wy9DXfezMwY5GsNuNURKeZ74tRZq4M8Se4aIVk=";
}
