# therock-patchelf

The patchelf that TheRock's CI image builds
(`dockerfiles/install_patchelf.sh` in TheRock): commit `d0f70ee` of
NixOS/patchelf, after release 0.18.0. TheRock's builds of the system
libraries it bundles, under `lib/rocm_sysdeps`, rewrite those libraries
with it.
