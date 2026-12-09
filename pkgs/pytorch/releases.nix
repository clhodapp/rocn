# SPDX-License-Identifier: MIT
#
# The torch releases that TheRock 10.2.0 builds, with their sources, with
# git submodules, as TheRock's checkout fetches them recursively. torch is
# AMD's fork ROCm/pytorch at the commit that AMD's torch
# <version>+rocm10.2.0 wheels record in torch/version.py. The companions
# are at the commits that torch's related_commits file names. All three
# releases build with triton 3.9.0+git0a6e13e6, which their wheels require.
# `companionVersions` holds the content of each companion's version.txt at
# its commit, which the wheel's version comes from (pkgs/pytorch), so that
# evaluating a package does not fetch the sources.
{ fetchFromGitHub }:
let
  github =
    owner: repo: rev: hash:
    fetchFromGitHub {
      inherit
        owner
        repo
        rev
        hash
        ;
      fetchSubmodules = true;
    };
in
{
  # The release that the names without a release suffix are.
  default = "2.15";

  "2.15" = {
    version = "2.15.0";
    torch =
      github "ROCm" "pytorch" "cac467815a8fc2062c5a9be323ce3580e689c1c3"
        "sha256-cV7wFWMH12hWwixVpdKAnRTvlV7E5fCUSiMPy/oxA1Y=";
    torchvision =
      github "pytorch" "vision" "b22811118b30f18ef02006fc6215a52140fd689f"
        "sha256-rNWO8wyofMEmd5cB8NbmpDKUQioup5sukygXbqayPMk=";
    torchaudio =
      github "ROCm" "audio" "3499c566ac4ca016990be74da9f49ee51ee4b092"
        "sha256-gUi9SUNjQdV/14eNfXfr5bO6XoHZaixjp4YUefWhJeM=";
    apex =
      github "ROCm" "apex" "11867be79cb16fe53bd8b1b898ea38b7508721ff"
        "sha256-DZnCk3slSdP3d9Vxtidd/6SFNe7blo4OarXL8dP63b0=";
    companionVersions = {
      torchvision = "0.29.2";
      torchaudio = "2.11.1";
      apex = "1.15.0";
    };
  };

  "2.14" = {
    version = "2.14.0";
    torch =
      github "ROCm" "pytorch" "4a9b2dfc02105f30e8bdcb78bcd2cf2167815c6e"
        "sha256-SCUtmdlbVHNkjRVDCbzgSEwkxxljBpInxBl0SFnRrDU=";
    torchvision =
      github "ROCm" "vision" "b7d540b22fab0df4673898fb0aec2fc6954cddac"
        "sha256-R+vMF/PzNoD/0abavEGAy1yyFuT61lw2NNwDcK/VXX0=";
    torchaudio =
      github "ROCm" "audio" "4c8abfdd423f40e5d04c073a4af5beec564ac630"
        "sha256-XzVBrjNh6kEemm2gUrHwjjuua6S5cWdUKjD24+TjnFM=";
    apex =
      github "ROCm" "apex" "172d26895969173213b2b4c206ed074103efe602"
        "sha256-25ivb4O9gl3CLpcEwU3Qpy6zItAgHVZBPhMz+sGi44Q=";
    companionVersions = {
      torchvision = "0.29.0a0";
      torchaudio = "2.11.0.3";
      apex = "1.14.0";
    };
  };

  "2.13" = {
    version = "2.13.0";
    torch =
      github "ROCm" "pytorch" "0e8e47fd5bb5cd734b6194b92e941075e932c925"
        "sha256-Lz/GxFHQ+u4f8BoOy4UQLpOsEt3J0Mv5O6RsIFvdlpI=";
    # setup.py takes the first cmake on PATH, which the build's
    # LD_LIBRARY_PATH can keep from running.
    torchPatches = [ ./torch-2.13-cmake-package.patch ];
    torchvision =
      github "ROCm" "vision" "53881ee74892a7c22f2b16a84b15a00f64a8bf68"
        "sha256-nP6ifTdpQzCpMfgzdIk90CmGkHhJkJXaWrToD2IQrn4=";
    torchaudio =
      github "ROCm" "audio" "289149bdf3061ea06e520a2fde1e5960bb3dc823"
        "sha256-5+ggo8uJLq8WhxtDgahaNdY/ixNpFk2LokCTk9y5OPw=";
    apex =
      github "ROCm" "apex" "68f9dc9e316c24ab9c974fafd302e8a7a56fdcff"
        "sha256-GfDPuoXCqIUFCtKCA5E+dfs0tprBXs9GhTc/lXXDIHs=";
    companionVersions = {
      torchvision = "0.28.0";
      torchaudio = "2.11.0.2";
      apex = "1.13.0";
    };
  };
}
