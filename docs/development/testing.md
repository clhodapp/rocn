# Testing

- `nix flake check --no-build` evaluates every package and the formatter
  check. An artifact without a lockfile evaluates to a derivation that
  fails when built and names the `rocn-lock` command that locks it.
- `nix flake check` also builds the `treefmt` check, which runs nixfmt
  over the Nix files.
- The sandbox build of an artifact is its test: the build replays only
  the downloads its lockfile records, and fails on any other.

GPU tests are not set up yet.
