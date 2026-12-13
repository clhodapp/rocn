# SPDX-License-Identifier: MIT
#
# A Python package-set overlay, for `python.override { packageOverrides }`
# or `pythonPackagesExtensions`, that adds `rocn`: TheRock's Python
# packages of ROCm and the wheels of its external-builds/pytorch and
# external-builds/jax for a set of GPU targets. It changes no other name
# of the set; polyfill.nix rebinds nixpkgs' torch, jax and the others to
# these. Each package installs wheels that pkgs/default.nix builds once
# for every target, for the set's Python, and takes its Python
# dependencies from the set. rocm-sdk, torch and torchvision are trees
# (pkgs/rocm-sdk/tree.py) of host packages and the device packages of the
# targets. jax and jaxlib are the wheels of PyPI, which TheRock installs.
#
# Each torch release is torch_<major>_<minor>, with its triton and
# companions under the same suffix; the names without a suffix are those
# of torch 2.15.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  patchelf,
  removeReferencesTo,
  rdma-core,
  ninja,
  openssl,
  python3,
  python314,
}:
{
  # The GPU targets of the families.
  targets,
  # TheRock's Python packages of ROCm installed for a Python and the
  # targets (pkgs/rocm-sdk/tree.nix).
  rocmSdkFor,
  # The external-builds/pytorch wheels of a Python and a torch release
  # (a key of pkgs/pytorch/releases.nix, or null for its default), and
  # TheRock's split of their torch and torchvision (pkgs/default.nix).
  pytorchFor,
  pytorchSplitFor,
  # The external-builds/jax wheels of a Python.
  jaxFor,
  # The source of TheRock's rocm-bootstrap (pkgs/default.nix).
  rocmBootstrapSrc,
  # The Python versions that ROCn builds rocm-sdk for, and those that it
  # builds the wheels of external-builds for. On a set of another
  # Python, a package of `rocn` throws when it is evaluated.
  sdkPythonVersions,
  wheelPythonVersions,
  # Store paths that the wheels' libraries name only in their debug
  # information, such as the compilers of their build
  # (pkgs/rocm-sdk/scrub-references.py).
  debugInfoPaths ? [ ],
}:
final: prev:
let
  inherit (final) python;

  # Commands that drop the references of an install that nothing loads:
  # run-path entries for directories that do not exist, such as the lib
  # directory of the wheel a library was built in, and the paths of
  # debugInfoPaths.
  dropUnusedReferences = ''
    ${python3.interpreter} ${../rocm-sdk/relative-runpaths.py} ${patchelf}/bin/patchelf $out
    ${python3.interpreter} ${../rocm-sdk/scrub-references.py} ${patchelf}/bin/patchelf \
      ${removeReferencesTo}/bin/remove-references-to $out ${lib.escapeShellArgs debugInfoPaths}
  '';

  # A package of a wheel that `wheel` (pkgs/pytorch/wheel.nix) holds.
  fromWheel =
    {
      wheel,
      pname ? wheel.pname,
      version ? wheel.version,
      # The wheel's file name, for a derivation that holds several.
      wheelName ? "*.whl",
      dependencies ? [ ],
      ...
    }@args:
    final.buildPythonPackage (
      removeAttrs args [
        "wheel"
        "wheelName"
      ]
      // {
        inherit pname version dependencies;
        format = "wheel";
        src = wheel;
        unpackPhase = ''
          runHook preUnpack
          mkdir dist
          cp "$src"/${wheelName} dist/
          runHook postUnpack
        '';
        sourceRoot = ".";
        postInstall = dropUnusedReferences + (args.postInstall or "");
        # The libraries hold GPU code, and the wheel build stripped them as
        # TheRock strips them; they are installed as built.
        dontStrip = true;
        dontPatchELF = true;
        # A dependency on the Python ninja package (apex has one) brings
        # ninja's setup hook, which would run ninja in place of the
        # wheel's build, install and check phases.
        dontUseNinjaBuild = true;
        dontUseNinjaInstall = true;
        dontUseNinjaCheck = true;
      }
    );

  rocm-sdk = rocmSdkFor python;

  # TheRock's GPU detection and target groupings, which torch's metadata
  # requires; torch runs without it, but a build that has torch in its
  # build-system checks torch's requirements.
  rocm-bootstrap = final.buildPythonPackage {
    pname = "rocm-bootstrap";
    version = "0.3.0";
    pyproject = true;
    src = rocmBootstrapSrc;
    build-system = [ final.setuptools ];
    pythonImportsCheck = [ "rocm_bootstrap" ];
  };

  # A package of TheRock's split of torch or torchvision
  # (pkgs/pytorch/kpack-split.nix) for the targets: a tree of the host
  # wheel's install and the device packages that the targets install.
  fromSplit =
    {
      split,
      pname,
      dependencies,
      # Commands that change the host install, run before the split.
      hostPostInstall ? "",
    }:
    let
      # The host wheel installed, with the files that a tree copies in its
      # kpackLibs output (pkgs/rocm-sdk/split-kpack.py). Its Python
      # dependencies are those of the tree.
      host = fromWheel {
        wheel = split;
        inherit pname;
        wheelName = "${pname}-*.whl";
        outputs = [
          "out"
          "kpackLibs"
        ];
        dontCheckRuntimeDeps = true;
        postInstall = hostPostInstall + ''
          ${python3.interpreter} ${../rocm-sdk/split-kpack.py} ${patchelf}/bin/patchelf $out $kpackLibs
        '';
      };
      devices = map (key: split.devicePackages.${key}) (
        lib.unique (lib.concatMap (t: split.chains.${t}) targets)
      );
    in
    final.buildPythonPackage {
      inherit pname dependencies;
      inherit (split) version;
      format = "other";
      dontUnpack = true;
      dontStrip = true;
      dontPatchELF = true;
      dontWrapPythonPrograms = true;
      installPhase = ''
        runHook preInstall
        ${python3.interpreter} ${../rocm-sdk/tree.py} all $out ${host} ${host.kpackLibs} \
          ${python.sitePackages} - ${lib.escapeShellArgs devices}
        runHook postInstall
      '';
      passthru = {
        inherit host devices split;
      };
    };

  # The packages of a torch release (a key of pkgs/pytorch/releases.nix,
  # or null for its default).
  release =
    rel:
    let
      built = pytorchFor python rel;
      split = pytorchSplitFor python rel;
      # The compiled extension modules of the apex host wheel, which the
      # packages of apex.optional-dependencies copy. The build fails if
      # they are not the modules of split.apex.apexExtensions.
      apexModules = stdenv.mkDerivation {
        pname = "apex-modules";
        inherit (split.apex) version;
        nativeBuildInputs = [ python3 ];
        buildCommand = ''
          site=$out/${python.sitePackages}
          mkdir -p $site
          python3 -c '
          import sys, zipfile
          wheel, site = sys.argv[1:3]
          names = set(sys.argv[3:])
          z = zipfile.ZipFile(wheel)
          modules = [n for n in z.namelist() if n.startswith("apex/") and n.count("/") == 1 and ".so" in n]
          found = {n[len("apex/"):].split(".")[0] for n in modules}
          if found != names:
              sys.exit(f"apex-modules: the wheel has {sorted(found - names)} beyond apexExtensions and lacks {sorted(names - found)}")
          for n in modules:
              z.extract(n, site)
          ' ${split.apex}/apex-*.whl $site ${lib.escapeShellArgs split.apex.apexExtensions}
          ${dropUnusedReferences}
        '';
      };
    in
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
      torch = fromSplit {
        split = split.torch;
        pname = "torch";
        # torch.compile compiles the C++ of its CPU kernels with the
        # compiler of torch._inductor.config.cpp.cxx, and
        # torch.utils.cpp_extension builds extensions with a C++ compiler
        # and ninja; each finds them through CXX or on PATH, and these are
        # the defaults, as in nixpkgs' torch. The inductor code cache
        # hashes files with openssl.
        hostPostInstall = ''
          torch=$out/${python.sitePackages}/torch
          substituteInPlace $torch/_inductor/config.py \
            --replace-fail '"clang++" if sys.platform == "darwin" else "g++"' '"${stdenv.cc}/bin/c++"'
          substituteInPlace $torch/_inductor/codecache.py \
            --replace-fail '"openssl"' '"${lib.getExe openssl}"'
          substituteInPlace $torch/utils/cpp_extension.py \
            --replace-fail "compiler = os.environ.get('CXX', 'c++')" \
              "compiler = os.environ.get('CXX', '${stdenv.cc}/bin/c++')" \
            --replace-fail "['ninja', '--version']" "['${lib.getExe ninja}', '--version']" \
            --replace-fail "['ninja', '-v']" "['${lib.getExe ninja}', '-v']"
        '';
        dependencies = with final; [
          filelock
          typing-extensions
          setuptools
          sympy
          networkx
          jinja2
          fsspec
          rocm-sdk
          rocm-bootstrap
          triton
        ];
      };
      torchvision = fromSplit {
        split = split.torchvision;
        pname = "torchvision";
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
      # apex from the host wheel of TheRock's split of the build with every
      # extension compiled, without the extension modules, which
      # apex.optional-dependencies.<module name> installs one by one.
      apex =
        let
          base = fromWheel {
            wheel = split.apex;
            pname = "apex";
            wheelName = "apex-*.whl";
            postInstall = ''
              rm $out/${python.sitePackages}/apex/*.so
              ${python3.interpreter} ${./apex-opt-in.py} $out/${python.sitePackages}
            '';
            optional-dependencies = lib.genAttrs split.apex.apexExtensions (name: [ (extension name) ]);
            dependencies = apexDependencies;
            passthru.modules = apexModules;
            # The host wheel requires rocm-bootstrap, for pip's choice of
            # device wheels, which nothing imports; apexDependencies holds
            # its other requirements. Its RECORD has a hash that does not
            # match _apex_nccl_allocator.py, which the unpacking of
            # pythonRemoveDeps rejects and pip does not check.
            dontCheckRuntimeDeps = true;
          };
          devices = map (key: split.apex.devicePackages.${key}) (
            lib.unique (lib.concatMap (t: split.apex.chains.${t}) targets)
          );
          # The module of one extension, copied from apexModules, with the
          # archives of its GPU code for the targets next to it, where HIP
          # looks for them relative to the module's real file.
          extension =
            name:
            final.buildPythonPackage {
              pname = "apex-${name}";
              inherit (base) version;
              format = "other";
              dontUnpack = true;
              dontStrip = true;
              dontPatchELF = true;
              # The setup hook of the Python ninja package that apex depends
              # on would run ninja in place of these phases.
              dontUseNinjaBuild = true;
              dontUseNinjaInstall = true;
              dontUseNinjaCheck = true;
              dependencies = [ base ];
              installPhase = ''
                runHook preInstall
                apex=$out/${python.sitePackages}/apex
                mkdir -p $apex/.kpack
                cp --reflink=auto ${apexModules}/${python.sitePackages}/apex/${name}.cpython-*.so $apex/
                for device in ${lib.escapeShellArgs devices}; do
                  ln -s $device/apex/.kpack/* $apex/.kpack/
                done
                runHook postInstall
              '';
            };
          apexDependencies = with final; [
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
        in
        base;
    };

  r_2_15 = release null;
  releases = {
    "2_15" = r_2_15;
    "2_14" = release "2.14";
    "2_13" = release "2.13";
  };

  # UCCL for a torch release (a key of pkgs/pytorch/releases.nix, or null
  # for its default) and the packages of that release. UCCL's wheel uses
  # the stable ABI of Python 3.12 and later, so the build against the
  # torch of Python 3.14 is installed for the other Pythons too.
  ucclFor =
    release: packages:
    fromWheel {
      wheel = (pytorchFor python314 release).uccl;
      dependencies = [
        final.intervaltree
        packages.torch
      ];
      nativeBuildInputs = [ patchelf ];
      # The build against the torch of Python 3.14 leaves that Python and
      # its rocm-sdk in the run path, where UCCL finds libamdhip64; the
      # run path names the rocm-sdk of this Python in their place. UCCL
      # also opens rdma-core's libibverbs with dlopen, which searches the
      # run path of the library that calls it.
      postFixup = ''
        find $out -name '*.so' | while read -r so; do
          rpath=$(patchelf --print-rpath "$so" | tr ':' '\n' \
            | grep -vE '^/nix/store/[a-z0-9]{32}-(python3-3\.[0-9]+\.[0-9]+|rocm-sdk-python3\.[0-9]+-[^/]*)(/|$)' \
            | paste -sd:)
          patchelf --set-rpath "$rpath" "$so"
          patchelf --add-rpath ${rocm-sdk}/${python.sitePackages}/_rocm_sdk_core/lib:${rocm-sdk}/${python.sitePackages}/_rocm_sdk_libraries/lib:${lib.getLib rdma-core}/lib "$so"
        done
      ''
      # The libraries name the headers of the Python they were built with
      # in their debug information.
      + lib.optionalString (python.pythonVersion != python314.pythonVersion) ''
        ${python3.interpreter} ${../rocm-sdk/scrub-references.py} ${patchelf}/bin/patchelf \
          ${removeReferencesTo}/bin/remove-references-to $out ${python314}
      '';
    };
  uccl_2_15 = ucclFor null r_2_15;
  uccl_2_14 = ucclFor "2.14" releases."2_14";
  uccl_2_13 = ucclFor "2.13" releases."2_13";

  # The JAX wheels of TheRock 10.2.0, for Python 3.12 and later, which
  # JAX 0.11 supports.
  jaxRocm = jaxFor python;
  pythonTag = "cp${lib.replaceStrings [ "." ] [ "" ] python.pythonVersion}";
  # The libraries of the JAX ROCm wheels find the ROCm libraries through
  # run paths that expect rocm-sdk's packages in the same site-packages
  # directory, as pip installs them. Here rocm-sdk is in another store
  # path, so its library directories are added to the run paths.
  rocmRunPath = {
    nativeBuildInputs = [ patchelf ];
    postFixup = ''
      find $out -name '*.so' -exec patchelf --add-rpath \
        ${rocm-sdk}/${python.sitePackages}/_rocm_sdk_core/lib:${rocm-sdk}/${python.sitePackages}/_rocm_sdk_libraries/lib {} \;
    '';
  };
  jaxlibWheels = {
    cp312 = {
      url = "https://files.pythonhosted.org/packages/51/d2/07c3ea737d65b328b00377462e0e5dc8993a8a88d2a8a89e1c42038a4e53/jaxlib-0.11.2-cp312-cp312-manylinux_2_27_x86_64.whl";
      sha256 = "6338a1f0956f60d02529404ac33a8070015a52635cdb6bbb15d0d199757077bb";
    };
    cp313 = {
      url = "https://files.pythonhosted.org/packages/24/ec/014b428c3a05837643768d08aeb8fb1289d119d3f9f6fba479dffae05dbc/jaxlib-0.11.2-cp313-cp313-manylinux_2_27_x86_64.whl";
      sha256 = "5f3cac8d7030c1f80a182025d7171ea3b1245162a710f6e58d25ee3fe1748aac";
    };
    cp314 = {
      url = "https://files.pythonhosted.org/packages/35/2e/85156ae0a42292ef8e648c503437c65e434f6c4370f44e7fe5d4f845e6da/jaxlib-0.11.2-cp314-cp314-manylinux_2_27_x86_64.whl";
      sha256 = "1f31d8a6b1fb13181ff1807757506d10f6e7cba6b2707f7f80f73b853cb2ff22";
    };
  };
  jax = rec {
    jaxlib = final.buildPythonPackage {
      pname = "jaxlib";
      version = "0.11.2";
      format = "wheel";
      src = fetchurl jaxlibWheels.${pythonTag};
      nativeBuildInputs = [ autoPatchelfHook ];
      buildInputs = [ stdenv.cc.cc.lib ];
      dependencies = with final; [
        scipy
        numpy
        ml-dtypes
      ];
    };
    jax-rocm10-pjrt = fromWheel (
      rocmRunPath
      // {
        wheel = jaxRocm;
        pname = "jax-rocm10-pjrt";
        wheelName = "jax_rocm10_pjrt-*.whl";
        dependencies = [ rocm-sdk ];
      }
    );
    jax-rocm10-plugin = fromWheel (
      rocmRunPath
      // {
        wheel = jaxRocm;
        pname = "jax-rocm10-plugin";
        wheelName = "jax_rocm10_plugin-*.whl";
        dependencies = [
          rocm-sdk
          jax-rocm10-pjrt
        ];
      }
    );
    jax = final.buildPythonPackage {
      pname = "jax";
      version = "0.11.2";
      format = "wheel";
      src = fetchurl {
        url = "https://files.pythonhosted.org/packages/ca/87/0c0ca8433e1135f6d1acd355cff21f31c3d433d937d6547aa545c8b060b8/jax-0.11.2-py3-none-any.whl";
        sha256 = "59e7ed9bd9ace049f4856752fe580c890e0164e1c023f40fadac386408daad66";
      };
      dependencies = with final; [
        jaxlib
        ml-dtypes
        numpy
        opt-einsum
        scipy
      ];
    };
  };

  packages =
    {
      inherit
        rocm-sdk
        rocm-bootstrap
        uccl_2_15
        uccl_2_14
        uccl_2_13
        ;
    }
    // jax
    // lib.concatMapAttrs (
      suffix: set: lib.mapAttrs' (name: lib.nameValuePair "${name}_${suffix}") set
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
    };
  # The names of an overlay cannot depend on the set it is applied to, so
  # the packages are defined for any Python, and a package for a Python
  # that ROCn lacks a build for throws when it is evaluated.
  supported =
    name:
    let
      versions = if name == "rocm-sdk" then sdkPythonVersions else wheelPythonVersions;
    in
    package:
    if lib.elem python.pythonVersion versions then
      package
    else
      throw "ROCn builds ${name} for Python ${lib.concatStringsSep ", " versions}; this package set has Python ${python.pythonVersion}";
in
{
  rocn = (prev.rocn or { }) // lib.mapAttrs supported packages;
}
