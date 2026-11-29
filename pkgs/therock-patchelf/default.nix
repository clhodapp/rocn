# SPDX-License-Identifier: MIT
#
# The patchelf of TheRock's CI image (dockerfiles/install_patchelf.sh),
# which builds a commit after 0.18.0 and marks its version. TheRock's
# builds of the system libraries it bundles rewrite their libraries with
# it.
{
  patchelf,
  fetchFromGitHub,
}:
patchelf.overrideAttrs (old: {
  version = "0.18.0+therock.d0f70eea5397";
  src = fetchFromGitHub {
    owner = "NixOS";
    repo = "patchelf";
    rev = "d0f70eea5397606c486857e0a105e53ec123904a";
    hash = "sha256-CWAlYVtcswIpOZj5Qyxswsy1pAnPUTTUDapJO9ar0Mc=";
  };
  postPatch = (old.postPatch or "") + ''
    echo "0.18.0+therock.d0f70eea5397" >version
  '';
})
