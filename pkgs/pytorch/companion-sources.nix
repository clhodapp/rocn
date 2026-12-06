# SPDX-License-Identifier: MIT
#
# The sources of the wheels that TheRock builds next to torch, at the
# commits that torch 2.15.0's related_commits file names, which TheRock's
# checkout reads, with their git submodules.
{ fetchFromGitHub }:
{
  torchvision = fetchFromGitHub {
    owner = "pytorch";
    repo = "vision";
    rev = "b22811118b30f18ef02006fc6215a52140fd689f";
    fetchSubmodules = true;
    hash = "sha256-rNWO8wyofMEmd5cB8NbmpDKUQioup5sukygXbqayPMk=";
  };
  torchaudio = fetchFromGitHub {
    owner = "ROCm";
    repo = "audio";
    rev = "3499c566ac4ca016990be74da9f49ee51ee4b092";
    fetchSubmodules = true;
    hash = "sha256-gUi9SUNjQdV/14eNfXfr5bO6XoHZaixjp4YUefWhJeM=";
  };
  apex = fetchFromGitHub {
    owner = "ROCm";
    repo = "apex";
    rev = "11867be79cb16fe53bd8b1b898ea38b7508721ff";
    fetchSubmodules = true;
    hash = "sha256-DZnCk3slSdP3d9Vxtidd/6SFNe7blo4OarXL8dP63b0=";
  };
}
