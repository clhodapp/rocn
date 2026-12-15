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
  writeText,
  binutils-unwrapped,
}:
{
  name,
  artifacts,
  # Libraries the artifacts link against beyond their build inputs, such
  # as the libpython of each rocgdb-py3.x.
  extraLibraries ? [ ],
  # The components of the artifacts to merge, such as "lib" and "dev",
  # from the directory names `<artifact>_<component>_<target>`; null
  # merges them all.
  components ? null,
  # Components to merge beyond `components` for some artifacts, by the
  # artifact's name, such as { blas = [ "test" ]; }.
  extraComponents ? { },
  # The patchelf that autoPatchelf rewrites the run paths of the copied
  # files with, which is the patchelf of TheRock (pkgs/therock-patchelf).
  # Each file is rewritten once: a second rewrite, such as the
  # --shrink-rpath of the fixup phase, can leave the PHDR segment of a
  # file that the first rewrite made larger outside every LOAD segment,
  # with the patchelf of nixpkgs and with the patchelf of TheRock. A phase
  # after the fixup fails the build on any ELF file that readelf rejects.
  patchelf,
}:
stdenv.mkDerivation (
  {
    preFixup = ''
      export PATH=${patchelf}/bin:$PATH
    '';
    dontPatchELF = true;
    postPhases = [ "checkElfPhase" ];
    checkElfPhase = ''
      bad=0
      while IFS= read -r -d "" file; do
        [ "$(head -c 4 "$file")" = "$(printf '\177ELF')" ] || continue
        if ${binutils-unwrapped}/bin/readelf -lW "$file" 2>&1 >/dev/null | grep -q .; then
          echo "readelf rejects $file:"
          ${binutils-unwrapped}/bin/readelf -lW "$file" 2>&1 >/dev/null | head -3
          bad=1
        fi
      done < <(find $out -type f -print0)
      [ "$bad" = 0 ]
    '';
  }
  // {
    inherit name;
    dontUnpack = true;
    nativeBuildInputs = [
      autoPatchelfHook
      makeWrapper
    ];
    buildInputs = lib.unique (lib.concatMap (a: a.passthru.libraries) artifacts) ++ extraLibraries;
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      shopt -s nullglob
      # The artifact directories to merge. The artifacts of several families
      # each hold the same `_generic` directories, built in separate builds;
      # the first of each is merged, as TheRock's Python packaging takes it
      # (pkgs/rocm-python-wheels).
      dirs=()
      declare -A generic
      for artifact in ${lib.escapeShellArgs artifacts}; do
        for dir in "$artifact"/artifacts/*; do
          [ -d "$dir" ] || continue
          name=$(basename "$dir")${
            lib.optionalString (components != null) ''

              component=''${name#*_}
              component=''${component%%_*}
              case " ${lib.concatStringsSep " " components} " in
                *" $component "*) ;;
                *) ${
                  if extraComponents == { } then
                    "continue"
                  else
                    ''
                      case ''${name%%_*} in
                      ${lib.concatStrings (
                        lib.mapAttrsToList (artifact: extra: ''
                          ${artifact}) case " ${lib.concatStringsSep " " extra} " in *" $component "*) ;; *) continue ;; esac ;;
                        '') extraComponents
                      )}
                        *) continue ;;
                      esac''
                } ;;
              esac''
          }
          if [[ $name == *_generic ]]; then
            [ -z "''${generic[$name]:-}" ] || continue
            generic[$name]=1
          fi
          dirs+=("$dir")
        done
      done
      for dir in "''${dirs[@]}"; do
        while IFS= read -r stage; do
          if [ -n "$stage" ] && [ -d "$dir/$stage" ]; then
            cp -r --no-preserve=mode,ownership "$dir/$stage"/. $out/
          fi
        done <"$dir/artifact_manifest.txt"
      done
      # The copies lost their modes; each file that is executable in a stage
      # directory is made executable again.
      for dir in "''${dirs[@]}"; do
        while IFS= read -r stage; do
          [ -n "$stage" ] && [ -d "$dir/$stage" ] || continue
          (cd "$dir/$stage" && find . -type f -perm -u+x -print0) |
            while IFS= read -r -d "" f; do chmod +x "$out/$f"; done
        done <"$dir/artifact_manifest.txt"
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
    # A build that takes the tree as an input finds ROCm and HIP in it.
    setupHook = writeText "rocm-tree-setup-hook.sh" ''
      export ROCM_PATH=@out@
      export HIP_PATH=@out@
    '';
    # The symbolic links between the slices of the artifacts resolve in the
    # merged tree. The stage directories are stripped as TheRock strips them.
    dontStrip = true;
  }
)
