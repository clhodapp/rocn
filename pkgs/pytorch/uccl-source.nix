# SPDX-License-Identifier: MIT
#
# The source of UCCL, which TheRock's external-builds/uccl checks out
# from the main branch of uccl-project/uccl without a pin: main as of the
# TheRock 10.2 release (2026-11-18), with its git submodules
# (thirdparty/rccl among them, whose headers the RCCL plugin builds
# against).
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "uccl-project";
  repo = "uccl";
  rev = "b49d00019ccfcc4f195a0940d4bfcf1e29db5a7e";
  fetchSubmodules = true;
  hash = "sha256-ZTzXVGC4s87sYwvNtVFMvZhoQo1z5v8ja2qdhlkh6r4=";
}
