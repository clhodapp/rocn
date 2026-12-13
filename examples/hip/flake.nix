# SPDX-License-Identifier: MIT
{
  description = "Builds a HIP program that uses rocBLAS with ROCn's hipStdenv for GPUs of the gfx120X family";

  nixConfig = {
    extra-substituters = [ "https://nix-cache.clhodapp.dev" ];
    extra-trusted-public-keys = [
      "nix-cache.clhodapp.dev-1:XV9+Oon4syQ1T63EtZgjcF+FcAQkOLr78BuY88n9pDM="
    ];
  };

  inputs = {
    rocn.url = "github:clhodapp/rocn";
    # ROCn's nixpkgs pin, so that the packages taken from nixpkgs, such as
    # CMake, are the builds that cache.nixos.org has.
    nixpkgs.follows = "rocn/nixpkgs";
  };

  outputs =
    { nixpkgs, rocn, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ rocn.overlays.default ];
      };

      # A stdenv that compiles HIP with TheRock's clang for gfx1200 and
      # gfx1201, with a ROCm tree of rocBLAS, the artifacts it depends on,
      # and the clang and HIP artifacts in the build inputs. CMake finds
      # the hip and rocblas packages in that tree, and saxpy keeps that
      # tree in its closure, in place of rocn.gfx120X.rocm.
      hipStdenv = pkgs.rocn.gfx120X.hipStdenvWithPackages (rocmPkgs: [ rocmPkgs.blas ]);
    in
    {
      packages.${system}.default = hipStdenv.mkDerivation {
        name = "saxpy";
        src = pkgs.lib.fileset.toSource {
          root = ./.;
          fileset = pkgs.lib.fileset.unions [
            ./CMakeLists.txt
            ./saxpy.hip
          ];
        };
        nativeBuildInputs = [ pkgs.cmake ];
      };

      # A shell with the compiler and ROCm tree of hipStdenv, for building
      # the project by hand. Its cmakeFlags variable has the CMake flags
      # that hipStdenv passes to the configure of a derivation: the wrapped
      # clang as the HIP compiler, and gfx1200 and gfx1201 as the GPU
      # targets.
      devShells.${system}.default = pkgs.mkShell.override { stdenv = hipStdenv; } {
        packages = [ pkgs.cmake ];
      };
    };
}
