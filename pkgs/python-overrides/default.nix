# SPDX-License-Identifier: MIT
#
# A Python package-set overlay, for `python.override { packageOverrides }`
# or `pythonPackagesExtensions`: TheRock's Python packages of ROCm and the
# wheels of its external-builds/pytorch, as Python packages of the set it
# is applied to. Each package installs the wheel that
# rocm-python-wheels.forPytorch builds for the set's Python, and takes its
# Python dependencies from the set.
#
# Each torch release is torch_<major>_<minor>, with its triton and
# companions under the same suffix; the names without a suffix are those
# of torch 2.15.
{
  lib,
  stdenv,
  patchelf,
  rdma-core,
  python314,
}:
{
  # rocm-python-wheels for the families (pkgs/default.nix).
  wheels,
  # The GPU targets of the families.
  targets,
}:
final: prev:
let
  inherit (final) python;

  # A package of a wheel that `wheel` (pkgs/pytorch/wheel.nix) holds.
  fromWheel =
    {
      wheel,
      pname ? wheel.pname,
      dependencies ? [ ],
      ...
    }@args:
    final.buildPythonPackage (
      removeAttrs args [ "wheel" ]
      // {
        inherit pname dependencies;
        inherit (wheel) version;
        format = "wheel";
        src = wheel;
        unpackPhase = ''
          runHook preUnpack
          mkdir dist
          cp "$src"/*.whl dist/
          runHook postUnpack
        '';
        sourceRoot = ".";
        # The libraries hold GPU code, and the wheel build stripped them as
        # TheRock strips them; they are installed as built.
        dontStrip = true;
        dontPatchELF = true;
      }
    );

  rocm-sdk = wheels.forPython python;

  # The external-builds/pytorch wheels of a torch release (a key of
  # pkgs/pytorch/releases.nix, or null for its default) for a Python.
  pytorchFor =
    release: py:
    wheels.forPytorch {
      python = py;
      rocmArch = targets;
      inherit release;
    };

  release =
    built:
    rec {
      triton = fromWheel {
        wheel = built.triton;
        # Triton compiles a helper module with a C compiler on first use,
        # and finds one through CC or on PATH; this compiler is the last
        # it tries.
        postInstall = ''
          substituteInPlace $out/${python.sitePackages}/triton/runtime/build.py \
            --replace-fail 'cc = gcc if gcc is not None else clang' \
              'cc = gcc if gcc is not None else clang if clang is not None else "${stdenv.cc}/bin/cc"' \
            --replace-fail 'cxx = gxx if gxx is not None else clangxx' \
              'cxx = gxx if gxx is not None else clangxx if clangxx is not None else "${stdenv.cc}/bin/c++"'
        '';
      };
      torch = fromWheel {
        wheel = built.torch;
        dependencies = with final; [
          filelock
          typing-extensions
          setuptools
          sympy
          networkx
          jinja2
          fsspec
          rocm-sdk
          triton
        ];
      };
      torchvision = fromWheel {
        wheel = built.torchvision;
        dependencies = with final; [
          numpy
          pillow
          torch
        ];
      };
      torchaudio = fromWheel {
        wheel = built.torchaudio;
        dependencies = [ torch ];
      };
      apex = fromWheel {
        wheel = built.apex;
        dependencies = with final; [
          cxxfilt
          tqdm
          numpy
          pyyaml
          pytest
          packaging
          matplotlib
          pandas
          py-cpuinfo
          build
          ninja
          wheel
          torch
        ];
      };
    };

  r_2_15 = release (pytorchFor null python);
  releases = {
    "2_15" = r_2_15;
    "2_14" = release (pytorchFor "2.14" python);
    "2_13" = release (pytorchFor "2.13" python);
  };

  # UCCL's wheel uses the stable ABI of Python 3.12 and later, so one
  # build, against the torch of Python 3.14, serves each of them.
  uccl_2_15 =
    if lib.versionAtLeast python.pythonVersion "3.12" then
      fromWheel {
        wheel = (pytorchFor null python314).uccl;
        dependencies = [
          final.intervaltree
          r_2_15.torch
        ];
        nativeBuildInputs = [ patchelf ];
        # UCCL opens rdma-core's libibverbs with dlopen, which searches the
        # run path of the library that calls it.
        postFixup = ''
          find $out -name '*.so' -exec patchelf --add-rpath ${lib.getLib rdma-core}/lib {} \;
        '';
      }
    else
      null;
in
{
  inherit rocm-sdk uccl_2_15;
}
// lib.concatMapAttrs (
  suffix: packages: lib.mapAttrs' (name: lib.nameValuePair "${name}_${suffix}") packages
) releases
// {
  inherit (r_2_15)
    triton
    torch
    torchvision
    torchaudio
    apex
    ;
  uccl = uccl_2_15;
}
