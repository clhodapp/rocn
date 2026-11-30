# therock-cmake

CMake 3.31.12, the version installed in TheRock's CI image. The CMake
version decides behaviour TheRock relies on, such as the policy range in
exported targets files.

nixpkgs now packages CMake 4, so this is the CMake package of the
nixos-25.05 branch of nixpkgs (revision `ac62194c`), the last built for
CMake 3.31, with the version and source changed. It keeps the two
nixpkgs patches that keep CMake's searches inside the Nix store:

- `000-nixpkgs-cmake-prefix-path.diff` adds `NIXPKGS_CMAKE_PREFIX_PATH`,
  which nixpkgs' setup hook uses to point `find_package` at the build
  inputs.
- `001-search-path.diff` stops CMake from searching `/usr` and other
  paths outside the store.

`setup-hook.sh` and `check-pc-files-hook.sh` are nixpkgs' CMake setup
hooks of the same revision.
