# SPDX-License-Identifier: MIT
#
# The TheRock source tree of one build stage: TheRock at the locked
# commit, with the submodules of the stage's source sets checked out at
# their paths, as `fetch_sources.py --stage` leaves it, and the
# submodules nested in those, which some sub-projects would otherwise
# check out with git at configure time. The checkouts are the git
# entries of sources/therock.json, fetched by the nix-purifiers library.
# The changes in patches/ apply to the tree last, with `patch -p1` from
# the TheRock root; each one says why ROCn carries it. A patch directly
# in patches/ applies to every stage, a patch in patches/<stage>/ to
# that stage alone, and a patch in patches/<stage>/<artifact>/ to the
# source of that artifact alone (`artifact`), so that the others keep
# their sources and
# their lockfiles.
{
  lib,
  pkgs,
  runCommand,
  purifier,
  lock,
  stage,
  # The artifact whose patches/<stage>/<artifact>/ also applies, or null.
  artifact ? null,
  submodules,
  # The patch directories, laid out alike (pkgs/compilers.nix): a patch
  # at the top applies to every stage, one in <stage>/ to the stage, one
  # in <stage>/<artifact>/ to that artifact.
  patchDirs,
  # The Python environment of TheRock's requirements.txt (therock-python).
  python,
  # Perl and CMake 3.31.12 (therock-cmake), which TheRock's CI image has
  # and which scripts of the sources name in their interpreter lines.
  perl,
  cmake,
}:
let
  fetch = purifier.fetchEntry { inherit pkgs; };
  entryAt =
    path: lib.findFirst (e: e.path == path) (throw "rocn: no source entry at '${path}'") lock.entries;
  pathOf =
    name:
    lock.submodules.${name}
      or (throw "rocn: source set names submodule '${name}', which TheRock does not have");
  roots = map pathOf submodules;
  under = path: builtins.any (root: path == root || lib.hasPrefix "${root}/" path) roots;
  # The patches at a path below each patch directory, in the order of
  # their file names.
  patchesIn =
    sub:
    map (patch: patch.path) (
      lib.sort (a: b: a.name < b.name) (
        lib.concatMap (
          root:
          let
            dir = root + sub;
          in
          lib.optionals (builtins.pathExists dir) (
            map (name: {
              inherit name;
              path = dir + "/${name}";
            }) (builtins.attrNames (lib.filterAttrs (_: type: type == "regular") (builtins.readDir dir)))
          )
        ) patchDirs
      )
    );
  # The tree of every stage, which therock-graph configures, takes the
  # patches of every stage.
  patches =
    if stage == "all" then
      lib.concatMap (
        dir: lib.optionals (builtins.pathExists dir) (lib.filesystem.listFilesRecursive dir)
      ) patchDirs
    else
      patchesIn ""
      ++ patchesIn "/${stage}"
      ++ lib.optionals (artifact != null) (patchesIn "/${stage}/${artifact}");
  # A parent before the submodules inside it.
  checkouts = lib.sort (a: b: lib.stringLength a.path < lib.stringLength b.path) (
    builtins.filter (e: under e.path) lock.entries
  );
in
# patchShebangs rewrites interpreter lines such as #!/bin/bash, which the
# build sandbox has no file for, to interpreters in the store, for each
# interpreter it finds on PATH: bash; TheRock's Python environment, so a
# python3 line names the Python that has TheRock's packages; Perl; and
# CMake.
runCommand
  "therock-source-${stage}${lib.optionalString (artifact != null) "-${artifact}"}-${lock.version}"
  {
    nativeBuildInputs = [
      python
      perl
      cmake
    ];
  }
  ''
    cp -r ${fetch (entryAt "therock")} $out
    chmod -R u+w $out
    ${lib.concatMapStrings (e: ''
      rm -rf "$out/${e.path}"
      mkdir -p "$(dirname "$out/${e.path}")"
      cp -r ${fetch e} "$out/${e.path}"
      chmod -R u+w "$out/${e.path}"
    '') checkouts}
    for p in ${lib.concatMapStringsSep " " (p: "${p}") patches}; do
      patch -d $out -p1 --no-backup-if-mismatch -i "$p"
    done
    patchShebangs --build $out
  ''
