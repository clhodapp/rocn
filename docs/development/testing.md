# Testing

- `nix flake check --no-build` evaluates every package and the formatter
  check. An artifact without a lockfile, or with one written with other
  configure flags, evaluates to a derivation that fails when built and
  names the `rocn-lock` command that locks it. The check `locks`
  (`configs/flake-parts/rocn`) throws at evaluation time while any
  artifact is in that state, listing them, so the evaluation fails too.
  The flags name the store paths of nixpkgs' Pythons, so a move of the
  `nixpkgs` pin stales every lockfile and fails this check until every
  artifact is relocked; the workspace's pin updates then hold `nixpkgs`
  back.
- `nix flake check` also builds the `treefmt` check, which runs nixfmt
  over the Nix files.
- The sandbox build of an artifact is its test: the build replays only
  the downloads its lockfile records, and fails on any other.

GPU tests are not set up yet.
