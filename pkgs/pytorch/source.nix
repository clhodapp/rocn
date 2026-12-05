# SPDX-License-Identifier: MIT
#
# The source of torch 2.15.0 as TheRock 10.2.0 built it: AMD's fork
# ROCm/pytorch at the commit that AMD's torch 2.15.0+rocm10.2.0 wheels
# record in torch/version.py, with its git submodules, which TheRock's
# checkout fetches recursively.
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "ROCm";
  repo = "pytorch";
  rev = "cac467815a8fc2062c5a9be323ce3580e689c1c3";
  fetchSubmodules = true;
  hash = "sha256-cV7wFWMH12hWwixVpdKAnRTvlV7E5fCUSiMPy/oxA1Y=";
}
