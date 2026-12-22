# SPDX-License-Identifier: MIT
#
# The ROCn package set, read at evaluation time from the two files that
# rocn-update writes: sources/therock.json (the TheRock release and its
# sources) and sources/BUILD_TOPOLOGY.toml (its artifact graph).
#
# Each TheRock artifact is one derivation (build-artifact.nix). An
# artifact is built once per GPU family when the topology marks it
# target-specific, or when an artifact it depends on is built per
# family; every other artifact is built once, with no GPU family, as
# TheRock's CI builds its generic stages (build_tools/configure_stage.py
# passes no THEROCK_AMDGPU_FAMILIES for them), so that adding a family
# builds only the artifacts of that family.
# The attributes, each a derivation:
#
#   rocn.<artifact>             an artifact built once
#   rocn.<artifact>-<family>    an artifact built for one family
#   rocn.<set>-<family>         the one build of artifacts that depend on
#                               each other (coBuilt), as
#                               blas-sparse-solver-gfx120X
#   rocn.therock-source-<stage> the source tree of a build stage
#   rocn.therock-python         the Python environment of the build tools
{
  lib,
  callPackage,
  purifier,
  # The host compiler: `name`, a key of ./compilers.nix, and the
  # nixpkgs packages `gcc` and `gfortran` (pkg-overlays/consumer-nixpkgs).
  compiler,
  # The Rust release builds (pkg-overlays/default).
  rust-bin,
}:
let
  runCommand = callPackage ({ runCommand }: runCommand) { };
  # The files of this repository that a build with the compiler takes.
  compilerFiles = (import ./compilers.nix).${compiler.name};
  lock = lib.importJSON ../sources/therock.json;
  topology = builtins.fromTOML (builtins.readFile ../sources/BUILD_TOPOLOGY.toml);

  # The GPU families to build, as TheRock names them in
  # cmake/therock_amdgpu_targets.cmake; the attribute drops the `-all`
  # or `-dgpu`.
  # The fourteen families cover each of the 31 targets once.
  families = [
    # Vega 10 (Vega 56, Vega 64, MI25).
    "gfx900-dgpu"
    # Renoir, Lucienne and Cezanne integrated GPUs.
    "gfx90c-igpu"
    # Radeon VII and MI50.
    "gfx906-dgpu"
    # MI100.
    "gfx908-dcgpu"
    # MI210 and MI250.
    "gfx90a-dcgpu"
    # MI300A and MI300X.
    "gfx94X-all"
    # MI350X and MI355X.
    "gfx950-all"
    # RDNA 1.
    "gfx101X-all"
    # RDNA 2, integrated GPUs included.
    "gfx103X-all"
    # RDNA 3, the 780M included.
    "gfx110X-all"
    # RDNA 3.5 integrated GPUs: Strix Point, Strix Halo, Krackan.
    "gfx115X-all"
    # gfx1170 and gfx1171 integrated GPUs.
    "gfx117X-all"
    # RDNA 4: RX 9060, RX 9070, Radeon AI PRO R9700.
    "gfx120X-all"
    # MI450.
    "gfx125X-all"
  ];
  # The GPU targets of each family, as cmake/therock_amdgpu_targets.cmake
  # of TheRock 10.2.0 lists them.
  familyTargets = {
    gfx900 = [ "gfx900" ];
    gfx90c = [ "gfx90c" ];
    gfx906 = [ "gfx906" ];
    gfx908 = [ "gfx908" ];
    gfx90a = [ "gfx90a" ];
    gfx94X = [ "gfx942" ];
    gfx950 = [ "gfx950" ];
    gfx101X = [
      "gfx1010"
      "gfx1011"
      "gfx1012"
    ];
    gfx103X = [
      "gfx1030"
      "gfx1031"
      "gfx1032"
      "gfx1033"
      "gfx1034"
      "gfx1035"
      "gfx1036"
    ];
    gfx110X = [
      "gfx1100"
      "gfx1101"
      "gfx1102"
      "gfx1103"
    ];
    gfx115X = [
      "gfx1150"
      "gfx1151"
      "gfx1152"
      "gfx1153"
    ];
    gfx117X = [
      "gfx1170"
      "gfx1171"
    ];
    gfx120X = [
      "gfx1200"
      "gfx1201"
    ];
    gfx125X = [ "gfx1250" ];
  };
  familyAttr =
    family:
    lib.foldr lib.removeSuffix family [
      "-all"
      "-dgpu"
      "-dcgpu"
      "-igpu"
    ];

  onLinux =
    a:
    (a.platform or "linux") == "linux"
    && !(builtins.elem "linux" (a.disable_platforms or [ ]))
    && !(builtins.elem "x86_64" (a.disable_processors or [ ]));
  # wsl-rocdxg, the driver for ROCm under WSL, is out of ROCn's scope:
  # TheRock's CI builds it with the include files of Microsoft's Windows
  # SDK.
  outOfScope = [ "wsl-rocdxg" ];
  artifacts = removeAttrs (lib.filterAttrs (_: onLinux) topology.artifacts) outOfScope;
  names = builtins.attrNames artifacts;

  # Libraries an artifact needs beyond the ones every artifact gets
  # (build-artifact.nix). They go to that artifact alone, so adding one
  # rebuilds nothing else.
  extraInputs = callPackage (
    {
      libX11,
      zlib,
      xorgproto,
      perl,
      # The runtime libraries of the GCC 13.3 gfortran (pkgs/therock-toolchain).
      gfortranLib,
    }:
    {
      # rocclr, which the HIP and OpenCL runtimes build on, includes
      # GL/glx.h, which includes X11/Xlib.h.
      core-hip = [
        libX11
        xorgproto
      ];
      core-ocl = [
        libX11
        xorgproto
      ];
      # hipify-perl starts with `#!/usr/bin/env perl`; the fixup rewrites
      # it to an interpreter of the host inputs, which RCCL runs it with.
      hipify = [ perl ];
      # The binutils that rocgdb and rocprofiler-systems (through timemory)
      # build compile against <zlib.h> from the system include path;
      # TheRock's CI image, built on the manylinux image, has zlib's
      # development files installed system-wide.
      rocgdb = [ zlib ];
      rocprofiler-systems = [ zlib ];
      # The test, benchmark and Fortran example programs of rocBLAS and
      # hipBLAS, and hipSOLVER's Fortran library and tests, link
      # libgfortran, which TheRock's CI image has in /usr/lib64; here it
      # is on their run paths as a library of the build.
      blas = [ gfortranLib ];
      solver = [ gfortranLib ];
    }
  ) { gfortranLib = lib.getLib compiler.gfortran.cc; };

  # Configure flags an artifact needs beyond the shared ones. TheRock
  # appends `<sub-project>_CMAKE_ARGS` to the configure of that
  # sub-project (cmake/therock_subproject.cmake).
  extraFlags = {
    # amdsmi installs its Python module where the system python3 keeps
    # site-packages, which it looks for in /usr; this places it in the
    # stage directory.
    core-amdsmi = [ "-Damdsmi_CMAKE_ARGS=-DAMDSMI_SYSTEM_PYTHON_SITELIB=lib/python3/site-packages" ];
  };

  # Environment variables an artifact needs, in the lock run and in the
  # sandbox build.
  extraEnv = {
    # Tensile, which rocBLAS and hipBLASLt generate their kernels with,
    # keeps compiled helper kernels in ~/.tensile for later builds on
    # the machine; a build has no home directory to keep them in.
    blas.TENSILE_DISABLE_HELPER_CACHE = "1";
  };

  # The artifacts each artifact builds against: those of the topology and
  # those the sub-project graph of TheRock adds, which src/rocn-deps
  # writes to sources/artifact-deps.json. TheRock's CI builds the groups
  # of a build stage together, so the topology leaves out dependencies
  # inside a stage, which a build of one artifact needs.
  artifactDeps = lib.importJSON ../sources/artifact-deps.json;
  # Artifacts that depend on each other, which TheRock's CI builds in one
  # tree: hipBLAS, in `blas`, links rocSOLVER, in `solver`, which builds
  # on rocSPARSE, in `sparse`, and on rocBLAS, in `blas`; rocSPARSE builds
  # on rocBLAS. Each set builds once, in one derivation, and each of its
  # artifacts is a package that links the artifact's directories of that
  # build. A dependency on one artifact of a set is a dependency on all of
  # them, as in AMD's packages of the release, where `blas` and `solver`
  # depend on each other.
  coBuilt = [
    [
      "blas"
      "sparse"
      "solver"
    ]
  ];
  setOf = name: lib.findFirst (set: builtins.elem name set) [ name ] coBuilt;
  depsOf =
    name:
    builtins.filter (d: artifacts ? ${d} && !(builtins.elem d (setOf name))) (
      lib.unique (
        lib.concatMap setOf (
          lib.concatMap (n: (artifacts.${n}.artifact_deps or [ ]) ++ (artifactDeps.${n} or [ ])) (setOf name)
        )
      )
    );
  closureOf = lib.genAttrs names (
    name: lib.unique (lib.concatMap (d: [ d ] ++ closureOf.${d}) (depsOf name))
  );
  # A target-specific artifact is built per family, except in a stage the
  # topology marks generic: TheRock's CI builds those once for every
  # family, and RCCL, in comm-libs, compiles for all its test targets
  # whatever family it is given.
  stageTypeOf = name: topology.build_stages.${stageOf artifacts.${name}.artifact_group}.type or null;
  perFamily = lib.genAttrs names (
    name:
    (artifacts.${name}.type == "target-specific" && stageTypeOf name != "generic")
    || builtins.any (d: perFamily.${d}) (depsOf name)
  );
  feature =
    name:
    artifacts.${name}.feature_name or (lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] name));

  # One source tree per build stage, with the source sets of every
  # artifact group in the stage, as TheRock's CI fetches them
  # (`fetch_sources.py --stage`): a group can read the sources of another
  # group in its stage, as `base` reads LLVM's version file.
  sourceOf =
    stage: artifact:
    callPackage ./therock-source {
      inherit
        lock
        purifier
        stage
        artifact
        ;
      inherit (compilerFiles) patchDirs;
      python = therock-python;
      cmake = therock-cmake;
      submodules = lib.unique (
        lib.concatMap (
          group:
          lib.concatMap (set: topology.source_sets.${set}.submodules or [ ]) (
            topology.artifact_groups.${group}.source_sets or [ ]
          )
        ) topology.build_stages.${stage}.artifact_groups
      );
    };
  sources = lib.mapAttrs (stage: _: sourceOf stage null) topology.build_stages;
  # The source of an artifact, or of a set built together: the source of
  # its stage, with the patches of patches/<stage>/<name>/ when there are
  # any.
  sourceFor =
    stage: name:
    if builtins.any (dir: builtins.pathExists (dir + "/${stage}/${name}")) compilerFiles.patchDirs then
      sourceOf stage name
    else
      sources.${stage};
  # The sub-project graph of TheRock, from a configure of the whole tree.
  therock-graph = callPackage ./therock-graph {
    python = therock-python;
    family = "gfx120X-all";
    src = callPackage ./therock-source {
      inherit lock purifier;
      stage = "all";
      inherit (compilerFiles) patchDirs;
      python = therock-python;
      cmake = therock-cmake;
      submodules = lib.unique (
        lib.concatMap (set: set.submodules or [ ]) (builtins.attrValues topology.source_sets)
      );
    };
  };

  stageOf =
    group:
    lib.findFirst (stage: builtins.elem group topology.build_stages.${stage}.artifact_groups)
      (throw "rocn: artifact group '${group}' is in no build stage")
      (builtins.attrNames topology.build_stages);

  # TheRock's build tools run in the Python environment of its
  # requirements.txt, locked by pip-purifier in locks/pip.json.
  therock-python = callPackage ./therock-python {
    requirements = ../sources/requirements.txt;
    lockFile = ../locks/pip.json;
  };

  gcc-prefix = callPackage ./gcc-prefix { inherit (compiler) gcc; };

  therock-cmake = callPackage ./therock-cmake { };

  therock-patchelf = callPackage ./therock-patchelf { };

  # A ROCm tree (pkgs/rocm-tree.nix) whose run paths are rewritten with
  # the patchelf of TheRock.
  rocmTree = args: callPackage ./rocm-tree.nix { } ({ patchelf = therock-patchelf; } // args);

  # The Pythons of THEROCK_DIST_PYTHON_EXECUTABLES (build-artifact.nix).
  distPythons = callPackage (
    {
      python311,
      python312,
      python313,
      python314,
    }:
    [
      python311
      python312
      python313
      python314
    ]
  ) { };

  buildArtifact = callPackage ./build-artifact.nix (
    {
      inherit lock gcc-prefix;
      inherit (compilerFiles) prebuilt;
      lockDir = ../locks/cmake;
      python = therock-python;
      inherit distPythons;
    }
    // removeAttrs toolchain [
      "override"
      "overrideDerivation"
    ]
  );
  # The tools of TheRock's CI image: GCC 13.3, CMake, patchelf and Rust.
  toolchain = callPackage ./therock-toolchain {
    inherit therock-cmake therock-patchelf;
    gcc-cc = compiler.gcc.cc;
    # TheRock's CI image installs Rust 1.95.0 with `rustup --profile
    # minimal` (dockerfiles/install_rust.sh).
    rust = rust-bin.stable."1.95.0".minimal;
    gfortran-cc = compiler.gfortran.cc;
  };

  # The artifacts whose part of TheRock's configure, when enabled, looks
  # for the Pythons of THEROCK_DIST_PYTHON_EXECUTABLES and
  # THEROCK_SHARED_PYTHON_EXECUTABLES: profiler/CMakeLists.txt for
  # rocprofiler-sdk and rocprofiler-systems, debug-tools/CMakeLists.txt
  # for rocgdb.
  readsPythons = [
    "rocprofiler-sdk"
    "rocprofiler-systems"
    "rocgdb"
  ];

  # The build of an artifact, or of the set it builds with.
  buildSet =
    family: set:
    let
      name = lib.concatStringsSep "-" set;
      first = builtins.head set;
    in
    buildArtifact {
      inherit name;
      artifacts = set;
      attr = if perFamily.${first} then "${name}-${familyAttr family}" else name;
      src = sourceFor (stageOf artifacts.${first}.artifact_group) name;
      features = map feature (set ++ closureOf.${first});
      families = lib.optional (family != null) family;
      # A dependency of the same build stage comes with its `stage`
      # output: TheRock builds a stage in one tree, where a sub-project
      # finds the whole stage directories of the ones before it. TheRock's
      # CI gives a later stage the artifacts alone.
      deps = lib.concatMap (
        d:
        let
          drv = if perFamily.${d} then byFamily.${family}.${d} else once.${d};
        in
        [ drv ]
        ++ lib.optional (
          stageOf artifacts.${d}.artifact_group == stageOf artifacts.${first}.artifact_group
        ) drv.stage
      ) closureOf.${first};
      extraBuildInputs = lib.unique (lib.concatMap (n: extraInputs.${n} or [ ]) set);
      extraFlags = lib.concatMap (n: extraFlags.${n} or [ ]) set;
      extraEnv =
        lib.foldl' (env: n: env // (extraEnv.${n} or { })) { } set
        // lib.optionalAttrs (builtins.any (n: builtins.elem n readsPythons) (set ++ closureOf.${first})) {
          # The configure looks for each Python of
          # THEROCK_DIST_PYTHON_EXECUTABLES, which the flags name only as
          # text; this puts the Pythons in the build.
          ROCN_DIST_PYTHONS = lib.concatMapStringsSep ";" (p: p.interpreter) distPythons;
        };
    };

  # An artifact of a set built together: its directories of the set's
  # build, linked, and the set's `stage` output.
  sliceOf =
    setBuild: name:
    runCommand "therock-${name}-${lock.version}"
      {
        outputs = [
          "out"
          "stage"
        ];
        passthru = setBuild.passthru // {
          inherit name;
          builtWith = setBuild;
        };
      }
      ''
        mkdir -p $out/artifacts
        for dir in ${setBuild}/artifacts/${name}_*; do
          if [ -d "$dir" ]; then ln -s "$dir" $out/artifacts/; fi
        done
        ln -s ${setBuild.stage} $stage
      '';

  build =
    family: name:
    let
      set = setOf name;
    in
    if set == [ name ] then
      buildSet family set
    else
      sliceOf (setBuilds.${toString family}.${lib.concatStringsSep "-" set}) name;
  # Each set of coBuilt, built once for a family.
  setBuilds = lib.genAttrs (map toString ([ null ] ++ families)) (
    family:
    lib.listToAttrs (
      map (
        set:
        lib.nameValuePair (lib.concatStringsSep "-" set) (
          buildSet (if family == "" then null else family) set
        )
      ) coBuilt
    )
  );

  once = lib.genAttrs (builtins.filter (n: !perFamily.${n}) names) (build null);
  byFamily = lib.genAttrs families (
    family: lib.genAttrs names (n: if perFamily.${n} then build family n else once.${n})
  );

  # TheRock's Python packages of ROCm for the given families, from the
  # generic artifacts and the artifacts of each family.
  rocmPythonWheels =
    wheelFamilies:
    let
      wheels = rocmPythonWheelsOf wheelFamilies;
      sdkFor =
        python:
        callPackage ./rocm-sdk {
          inherit python wheels;
          patchelf = therock-patchelf;
          systemLibraryDirs = [
            "${once.core-ocl-icd}/artifacts/core-ocl-icd_lib_generic/core/ocl-icd/stage/lib"
            "${python}/lib"
          ];
          otherPythons = builtins.filter (p: p.pythonVersion != python.pythonVersion) distPythons;
        };
    in
    wheels.overrideAttrs (old: {
      passthru = old.passthru // {
        # The packages installed for a Python of nixpkgs (pkgs/rocm-sdk).
        forPython = sdkFor;
        # TheRock's external-builds/pytorch wheels for a Python of
        # nixpkgs, against these packages (pkgs/pytorch), for the targets
        # `rocmArch` lists or, when it is empty, every target the packages
        # have.
        forPytorch =
          {
            python,
            rocmArch ? [ ],
            # A torch release of pkgs/pytorch/releases.nix; null for its
            # default.
            release ? null,
            # The name of the set of targets in the wheels' lockfiles
            # (pkgs/pytorch); null for the shared lockfiles.
            lockVariant ? null,
          }:
          callPackage ./pytorch {
            inherit
              python
              rocmArch
              release
              toolchain
              lockVariant
              ;
            inherit (compilerFiles) wheelEnv tritonPatches;
            rocmSdk = sdkFor python;
            therockSrc = sources.${stageOf artifacts.base.artifact_group};
            sourcesDir = ../sources;
            locksDir = ../locks;
          };
        # TheRock's external-builds/jax wheels for a Python of nixpkgs,
        # against these packages (pkgs/jax), for the targets `rocmArch`
        # lists.
        forJax =
          { python, rocmArch }:
          callPackage ./jax {
            inherit (toolchain) stdenv mkShell cmake-purifier;
            inherit python rocmArch;
            rocmSdk = sdkFor python;
            lockDir = ../locks/cmake;
          };
      };
    });
  # TheRock's Python packages of ROCm for every family: the host packages
  # and a rocm-sdk-device-<target> package for each target, the superset
  # rocm-sdk-core that the multi-target builds of TheRock's CI build
  # against (external-builds/pytorch/build_prod_wheels.py).
  allWheels = rocmPythonWheels families;
  allTargets = lib.concatMap (f: familyTargets.${familyAttr f}) families;
  # TheRock's external-builds/pytorch wheels of a torch release for a
  # Python, built once for every target, as TheRock's CI builds them for
  # its families (.github/workflows/multi_arch_build_portable_linux_pytorch_wheels.yml).
  pytorchMultiArch =
    python: release:
    allWheels.forPytorch {
      inherit python release;
      rocmArch = allTargets;
      lockVariant = "multiarch";
    };
  # The HIP runtime and its compiler as one ROCm tree, for building and
  # running HIP programs.
  rocm-hip = rocmTree {
    name = "rocm-hip-${lock.version}";
    artifacts = map (n: once.${n}) [
      "base"
      "sysdeps"
      "amd-llvm"
      "core-runtime"
      "core-kpack"
      "core-hip"
    ];
  };
  # The source of TheRock's rocm-bootstrap, which the wheel splitter runs
  # and torch's metadata requires. Its target table names no gfx1170 or
  # gfx1171, which TheRock's release does not build for; the patch adds
  # them as LLVM defines them.
  rocmBootstrapSrc = callPackage (
    { applyPatches }:
    applyPatches {
      name = "rocm-bootstrap-source";
      src = "${sources.${stageOf artifacts.base.artifact_group}}/rocm-systems/python/rocm-bootstrap";
      patches = [ ./pytorch/rocm-bootstrap-gfx117x.patch ];
    }
  ) { };
  kpackSplit = callPackage ./pytorch/kpack-split.nix {
    therockSrc = sources.${stageOf artifacts.base.artifact_group};
    rocmBootstrap = rocmBootstrapSrc;
    rocmHip = rocm-hip;
  };
  # The torch and torchvision wheels of pytorchMultiArch split into a host
  # wheel and a device wheel for each target, as TheRock's CI splits them.
  pytorchSplit =
    python: release:
    let
      built = pytorchMultiArch python release;
      # aotriton's kernel images for a group of targets, which the
      # torch-fat split puts in a device wheel of that group.
      aotritonGroup =
        target:
        lib.findFirst (g: lib.hasPrefix g.prefix target) null [
          {
            prefix = "gfx110";
            key = "gfx110x";
          }
          {
            prefix = "gfx115";
            key = "gfx115x";
          }
          {
            prefix = "gfx120";
            key = "gfx12_0";
          }
        ];
    in
    {
      torch = kpackSplit {
        wheel = built.torch;
        devicePackagePrefix = "amd-torch-device";
        overlayRoot = "torch";
        wheelType = "torch-fat";
        chains = lib.genAttrs allTargets (
          t: [ t ] ++ lib.optional (aotritonGroup t != null) (aotritonGroup t).key
        );
      };
      torchvision = kpackSplit {
        wheel = built.torchvision;
        devicePackagePrefix = "amd-torchvision-device";
        overlayRoot = "torchvision";
        chains = lib.genAttrs allTargets (t: [ t ]);
      };
      # apex with its extensions compiled (pkgs/pytorch), which TheRock's
      # CI leaves to compile on first use and does not split.
      apex =
        kpackSplit {
          wheel = built.apex;
          devicePackagePrefix = "amd-apex-device";
          overlayRoot = "apex";
          chains = lib.genAttrs allTargets (t: [ t ]);
        }
        // {
          # The module names of its extensions (pkgs/pytorch/releases.nix).
          inherit (torchReleases.${if release == null then torchReleases.default else release})
            apexExtensions
            ;
        };
    };
  torchReleases = callPackage ./pytorch/releases.nix { };
  # TheRock's external-builds/jax wheels for a Python, built once for
  # every target, as TheRock's CI builds them
  # (.github/workflows/multi_arch_build_linux_jax_wheels.yml).
  jaxMultiArch =
    python:
    allWheels.forJax {
      inherit python;
      rocmArch = allTargets;
    };
  # TheRock's Python packages of ROCm for a Python and a set of GPU
  # targets, as the scopes install them (pkgs/rocm-sdk/tree.nix): the host
  # packages of allWheels, which TheRock's release pairs with the device
  # packages of any set of targets, and a device package for each target.
  sdkHost =
    python:
    (allWheels.forPython python).override {
      hostOnly = true;
      buildPython = therock-python;
      debugInfoPaths = [
        compiler.gcc.cc
        compiler.gfortran.cc
      ];
    };
  sdkDevices = lib.genAttrs allTargets (
    target:
    callPackage ./rocm-sdk/device.nix {
      inherit target;
      wheels = allWheels;
      # The layout under site-packages is the same for every Python.
      host = sdkHost (lib.last distPythons);
      patchelf = therock-patchelf;
    }
  );
  sdkTree =
    python: targets:
    callPackage ./rocm-sdk/tree.nix {
      host = sdkHost python;
      devices = map (t: sdkDevices.${t}) targets;
    };
  # The packages a consumer builds on, for the families named by their
  # attributes (docs/development/consumer-interface.md). The families are
  # taken newest first, whatever order the list has, so each set of
  # families is one set of derivations.
  familyScope =
    attrs:
    let
      unknown = lib.subtractLists (map familyAttr families) attrs;
      ordered = builtins.filter (f: builtins.elem (familyAttr f) attrs) (lib.reverseList families);
      orderedAttrs = map familyAttr ordered;
      targets = lib.concatMap (a: familyTargets.${a}) orderedAttrs;
      wheels = rocmPythonWheels ordered;
      rocm = rocmTree {
        name = "rocm-${lib.concatStringsSep "-" orderedAttrs}-${lock.version}";
        inherit (wheels.passthru) artifacts;
        # The debug tools build rocgdb for each of these Pythons.
        extraLibraries = distPythons;
      };
      # A ROCm tree of the artifacts that a function selects from
      # `rocmPkgs`, and the artifacts they depend on, for a program that
      # needs part of ROCm and not the whole tree in its closure:
      # `rocmWithPackages (rocmPkgs: [ rocmPkgs.blas rocmPkgs.rocwmma ])`. Each
      # field of `rocmPkgs` is the package of an artifact; for an
      # artifact built per family, the package of the first family of
      # the scope, and the tree takes the artifact of every family. An
      # artifact of a set of coBuilt brings the rest of the set, whose
      # libraries it links.
      rocmWithPackages = selectionTree [
        "lib"
        "run"
        "dev"
      ];
      # The tree of `rocmWithPackages select`, with the given components of
      # the artifacts (pkgs/rocm-tree.nix), or all of them for null.
      selectionTree =
        components: select:
        let
          # Each field is the package of an artifact, with `test` and `doc`,
          # which select those components of the artifact as well.
          rocmPkgs = lib.genAttrs names (
            n:
            (if perFamily.${n} then byFamily.${builtins.head ordered}.${n} else once.${n})
            // lib.genAttrs [ "test" "doc" ] (component: {
              rocnComponent = component;
              artifact = n;
            })
          );
          chosen = select rocmPkgs;
          markers = builtins.filter (x: x ? rocnComponent) chosen;
          selectedNames = lib.unique (
            map (p: p.passthru.name) (builtins.filter (x: !(x ? rocnComponent)) chosen)
            ++ map (m: m.artifact) markers
          );
          extraComponents = lib.foldl' (
            acc: m: acc // { ${m.artifact} = lib.unique ((acc.${m.artifact} or [ ]) ++ [ m.rocnComponent ]); }
          ) { } markers;
          selected = lib.unique (
            lib.concatMap (n: setOf n ++ lib.concatMap (m: closureOf.${m}) (setOf n)) selectedNames
          );
        in
        rocmTree {
          name = "rocm-${lib.concatStringsSep "-" orderedAttrs}-${
            lib.concatStringsSep "-" (lib.sort (a: b: a < b) selectedNames)
          }${lib.optionalString (components != null) "-${lib.concatStringsSep "-" components}"}${
            lib.concatStrings (
              lib.mapAttrsToList (a: cs: lib.concatMapStrings (c: "-${a}.${c}") cs) extraComponents
            )
          }-${lock.version}";
          artifacts = lib.concatMap (
            n: if perFamily.${n} then map (f: byFamily.${f}.${n}) ordered else [ once.${n} ]
          ) selected;
          extraLibraries = distPythons;
          inherit components extraComponents;
        };
      pythonOverrides = callPackage ./python-overrides { } {
        inherit targets;
        rocmSdkFor = python: sdkTree python targets;
        pytorchFor = pytorchMultiArch;
        pytorchSplitFor = pytorchSplit;
        jaxFor = jaxMultiArch;
        inherit rocmBootstrapSrc;
        sdkPythonVersions = map (p: p.pythonVersion) distPythons;
        wheelPythonVersions = [
          "3.12"
          "3.13"
          "3.14"
        ];
        debugInfoPaths = [
          compiler.gcc.cc
          compiler.gfortran.cc
        ];
      };
    in
    if unknown != [ ] then
      throw "ROCn has no GPU families ${lib.concatStringsSep ", " unknown}."
    else if attrs == [ ] then
      throw "forFamilies takes at least one GPU family."
    else
      {
        inherit rocm targets;
        inherit rocmWithPackages;
        hipStdenv = callPackage ./hip-stdenv { } { inherit rocm targets; };
        # A hipStdenv over the tree of `rocmWithPackages select`, with the
        # clang and HIP artifacts that the stdenv compiles with added to
        # the selection and the lib, run and dev components of the
        # artifacts, so that the programs it builds have that tree in
        # their closure in place of `rocm`:
        # `hipStdenvWithPackages (rocmPkgs: [ rocmPkgs.blas ])`.
        hipStdenvWithPackages =
          select:
          callPackage ./hip-stdenv { } {
            rocm = selectionTree [ "lib" "run" "dev" ] (
              rocmPkgs:
              select rocmPkgs
              ++ [
                rocmPkgs.amd-llvm
                rocmPkgs.core-hip
              ]
            );
            inherit targets;
          };
        inherit pythonOverrides;
      }
      # python311 to python314: the Pythons of distPythons with
      # pythonOverrides as their packageOverrides. With overlays.default
      # these are the Pythons of ROCn's nixpkgs pin, so their package sets
      # are the derivations that the binary cache has.
      // lib.listToAttrs (
        map (
          python:
          lib.nameValuePair "python${lib.replaceStrings [ "." ] [ "" ] python.pythonVersion}" (
            python.override { packageOverrides = pythonOverrides; }
          )
        ) distPythons
      );
  rocmPythonWheelsOf =
    wheelFamilies:
    callPackage ./rocm-python-wheels {
      inherit (toolchain) stdenv;
      # The packager reads TheRock's build_tools/ and cmake/, which the
      # source of each stage has.
      src = sources.${stageOf artifacts.base.artifact_group};
      python = therock-python;
      patchelf = therock-patchelf;
      inherit (lock) version;
      families = wheelFamilies;
      artifacts =
        builtins.attrValues once
        ++ lib.concatMap (
          family: builtins.attrValues (lib.filterAttrs (n: _: perFamily.${n}) byFamily.${family})
        ) wheelFamilies;
    };
in
once
// lib.concatMapAttrs (
  family: set:
  lib.mapAttrs' (n: drv: lib.nameValuePair "${n}-${familyAttr family}" drv) (
    lib.filterAttrs (n: _: perFamily.${n}) set
  )
) byFamily
// lib.concatMapAttrs (
  family: sets: lib.mapAttrs' (n: drv: lib.nameValuePair "${n}-${familyAttr family}" drv) sets
) (removeAttrs setBuilds [ "" ])
// lib.mapAttrs' (stage: drv: lib.nameValuePair "therock-source-${stage}" drv) sources
// {
  inherit
    therock-python
    gcc-prefix
    therock-graph
    therock-cmake
    ;
  inherit rocm-hip;
  # A scope of the consumer packages for a list of families.
  forFamilies = familyScope;
  # A polyfill overlay of a Python package set, applied after a scope's
  # pythonOverrides: binds nixpkgs' names torch, jax and the others to the
  # packages of `rocn` (pkgs/python-overrides/polyfill.nix).
  pythonPolyfill = import ./python-overrides/polyfill.nix;
  # The multi-target Python builds that the scopes install from, for the
  # tooling of docs/development/commands.md.
  multiArch = {
    inherit
      allWheels
      allTargets
      pytorchMultiArch
      pytorchSplit
      jaxMultiArch
      sdkHost
      sdkDevices
      sdkTree
      ;
  };
}
// lib.genAttrs (map familyAttr families) (attr: familyScope [ attr ])
