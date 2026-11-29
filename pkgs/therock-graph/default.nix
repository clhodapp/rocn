# SPDX-License-Identifier: MIT
#
# The sub-project graph of TheRock, as its configure computes it with
# every artifact enabled: artifact_subprojects.json, the sub-projects of
# each artifact, and therock_consumer_graph.json, the sub-projects each
# sub-project builds against. pkgs/default.nix reads the artifact
# dependencies from them. The configure only declares the sub-projects;
# it builds none of them.
{
  stdenv,
  cmake,
  ninja,
  python,
  patchelf,
  src,
  family,
}:
stdenv.mkDerivation {
  name = "therock-graph";
  inherit src;
  nativeBuildInputs = [
    cmake
    ninja
    python
    patchelf
  ];
  dontUseCmakeConfigure = true;
  buildPhase = ''
    runHook preBuild
    cmake -S . -B build -G Ninja \
      -DTHEROCK_ENABLE_ALL=ON \
      -DTHEROCK_BUNDLE_SYSDEPS=ON \
      -DTHEROCK_AMDGPU_FAMILIES=${family}
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp build/artifact_subprojects.json build/therock_consumer_graph.json $out/
    runHook postInstall
  '';
}
