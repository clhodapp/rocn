# SPDX-License-Identifier: MIT
#
# A ROCm tree: the stage directories of the given artifacts, merged as
# `fileset_tool.py artifact-flatten` merges them in TheRock, into one
# prefix with bin/, include/, lib/ and lib/llvm/. The artifacts link
# against the libraries of nixpkgs (libelf, libnuma, libdrm and the
# others) without a run path to them, since TheRock's sub-builds pass no
# LDFLAGS to the link; autoPatchelfHook adds one, for each library a
# binary needs that the tree does not provide. The libraries are the
# build inputs of the artifacts (passthru.libraries of build-artifact.nix).
{
  lib,
  stdenv,
  autoPatchelfHook,
  makeWrapper,
}:
{
  name,
  artifacts,
}:
stdenv.mkDerivation {
  inherit name;
  dontUnpack = true;
  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = lib.unique (lib.concatMap (a: a.passthru.libraries) artifacts);
  installPhase = ''
    runHook preInstall
    mkdir -p $out
    shopt -s nullglob
    for artifact in ${lib.escapeShellArgs artifacts}; do
      for dir in "$artifact"/artifacts/*; do
        [ -d "$dir" ] || continue
        while IFS= read -r stage; do
          if [ -n "$stage" ] && [ -d "$dir/$stage" ]; then
            cp -r --no-preserve=mode,ownership "$dir/$stage"/. $out/
          fi
        done <"$dir/artifact_manifest.txt"
      done
    done
    # The copies lost their modes; each file that is executable in a stage
    # directory is made executable again.
    for artifact in ${lib.escapeShellArgs artifacts}; do
      for dir in "$artifact"/artifacts/*; do
        [ -d "$dir" ] || continue
        while IFS= read -r stage; do
          [ -n "$stage" ] && [ -d "$dir/$stage" ] || continue
          (cd "$dir/$stage" && find . -type f -perm -u+x -print0) |
            while IFS= read -r -d "" f; do chmod +x "$out/$f"; done
        done <"$dir/artifact_manifest.txt"
      done
    done
    # The CMake files of the artifacts read /var/empty/rocm where TheRock's
    # sources have /opt/rocm, as the CMake setup hook of nixpkgs rewrote
    # them; in the tree, those fallbacks are the tree itself.
    grep -rlIZ --include='*.cmake' /var/empty/rocm $out |
      xargs -0 -r sed -i "s|/var/empty/rocm|$out|g"
    # HIP's programs read ROCM_PATH and HIP_PATH, which name the tree, as
    # the wrappers of nixpkgs' clr set them.
    for program in $out/bin/hipcc $out/bin/hipconfig; do
      if [ -x "$program" ]; then
        wrapProgram "$program" \
          --set-default ROCM_PATH $out \
          --set-default HIP_PATH $out \
          --set-default HIP_PLATFORM amd
      fi
    done
    runHook postInstall
  '';
  # The symbolic links between the slices of the artifacts resolve in the
  # merged tree. The stage directories are stripped as TheRock strips them.
  dontStrip = true;
}
