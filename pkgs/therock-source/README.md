# therock-source

The TheRock source tree of one build stage, as TheRock's
`fetch_sources.py --stage` leaves it: TheRock's locked commit, with the
submodules of the stage checked out in their places, and the submodules
nested in those. The checkouts are the git entries of
`sources/therock.json`.

The patches in `patches/` apply last, with `patch -p1` from the TheRock
root:

- a patch directly in `patches/` applies to every stage;
- a patch in `patches/<stage>/` applies to that stage;
- a patch in `patches/<stage>/<artifact>/` applies to the source of that
  artifact only, so the other artifacts of the stage keep their sources
  and builds.

Each patch says why ROCn carries it. Interpreter lines such as
`#!/bin/bash` are rewritten to the store, as in every nixpkgs build.
