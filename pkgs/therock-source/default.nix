# SPDX-License-Identifier: MIT
#
# The TheRock source tree of one build stage: TheRock at the locked
# commit, with the submodules of the stage's source sets checked out at
# their paths, as `fetch_sources.py --stage` leaves it, and the
# submodules nested in those, which some sub-projects would otherwise
# check out with git at configure time. The checkouts are the git
# entries of sources/therock.json, fetched by the nix-purifiers library.
# The changes in patches/ apply to the tree last, with `patch -p1` from
# the TheRock root; each one says why ROCn carries it.
{
  lib,
  pkgs,
  runCommand,
  purifier,
  lock,
  stage,
  submodules,
}:
let
  fetch = purifier.fetchEntry { inherit pkgs; };
  entryAt = path: lib.findFirst (e: e.path == path) (throw "rocn: no source entry at '${path}'") lock.entries;
  pathOf =
    name: lock.submodules.${name} or (throw "rocn: source set names submodule '${name}', which TheRock does not have");
  roots = map pathOf submodules;
  under = path: builtins.any (root: path == root || lib.hasPrefix "${root}/" path) roots;
  # A parent before the submodules inside it.
  patches = lib.filesystem.listFilesRecursive ../../patches;
  checkouts = lib.sort (a: b: lib.stringLength a.path < lib.stringLength b.path) (
    builtins.filter (e: under e.path) lock.entries
  );
in
runCommand "therock-source-${stage}-${lock.version}" { } ''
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
''
