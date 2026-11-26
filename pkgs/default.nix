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
#   rocn.therock-source-<stage> the source tree of a build stage
#   rocn.therock-python         the Python environment of the build tools
{
  lib,
  callPackage,
  purifier,
}:
let
  lock = lib.importJSON ../sources/therock.json;
  topology = builtins.fromTOML (builtins.readFile ../sources/BUILD_TOPOLOGY.toml);

  # The GPU families to build, as TheRock names them in
  # cmake/therock_amdgpu_targets.cmake; the attribute drops the `-all`
  # or `-dgpu`.
  families = [
    "gfx110X-all"
    "gfx115X-all"
    "gfx120X-all"
    # Radeon VII.
    "gfx906-dgpu"
    # Vega 56 and Vega 64.
    "gfx900-dgpu"
  ];
  familyAttr = family: lib.removeSuffix "-dgpu" (lib.removeSuffix "-all" family);

  onLinux =
    a:
    (a.platform or "linux") == "linux"
    && !(builtins.elem "linux" (a.disable_platforms or [ ]))
    && !(builtins.elem "x86_64" (a.disable_processors or [ ]));
  artifacts = lib.filterAttrs (_: onLinux) topology.artifacts;
  names = builtins.attrNames artifacts;

  # Libraries an artifact needs beyond the ones every artifact gets
  # (build-artifact.nix). They go to that artifact alone, so adding one
  # rebuilds nothing else.
  extraInputs = callPackage (
    {
      libX11,
      xorgproto,
      perl,
    }:
    {
      # rocclr includes GL/glx.h, which includes X11/Xlib.h.
      core-hip = [
        libX11
        xorgproto
      ];
      # hipify-perl starts with `#!/usr/bin/env perl`; the fixup rewrites
      # it to an interpreter of the host inputs, which RCCL runs it with.
      hipify = [ perl ];
    }
  ) { };

  # Configure flags an artifact needs beyond the shared ones. TheRock
  # appends `<sub-project>_CMAKE_ARGS` to the configure of that
  # sub-project (cmake/therock_subproject.cmake).
  extraFlags = {
    # amdsmi installs its Python module where the system python3 keeps
    # site-packages, which it looks for in /usr; this places it in the
    # stage directory.
    core-amdsmi = [ "-Damdsmi_CMAKE_ARGS=-DAMDSMI_SYSTEM_PYTHON_SITELIB=lib/python3/site-packages" ];
    # rccl-translate pretranslates the gfx1250 code of RCCL for the rocjitsu
    # emulator, which takes over 40 GB of memory; no family of ROCn holds
    # gfx1250.
    rccl = [ "-Drccl-translate_CMAKE_ARGS=-DRCCL_TRANSLATE_RUN_PRETRANSLATE=OFF" ];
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
  depsOf =
    name:
    builtins.filter (d: artifacts ? ${d}) (
      lib.unique ((artifacts.${name}.artifact_deps or [ ]) ++ (artifactDeps.${name} or [ ]))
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
  sources = lib.mapAttrs (
    stage: s:
    callPackage ./therock-source {
      inherit lock purifier stage;
      patchDir = ../patches;
      python = therock-python;
      submodules = lib.unique (
        lib.concatMap (
          group:
          lib.concatMap (set: topology.source_sets.${set}.submodules or [ ]) (
            topology.artifact_groups.${group}.source_sets or [ ]
          )
        ) s.artifact_groups
      );
    }
  ) topology.build_stages;
  # The sub-project graph of TheRock, from a configure of the whole tree.
  therock-graph = callPackage ./therock-graph {
    python = therock-python;
    family = "gfx120X-all";
    src = callPackage ./therock-source {
      inherit lock purifier;
      stage = "all";
      patchDir = ../patches;
      python = therock-python;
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

  gcc-prefix = callPackage ./gcc-prefix { };

  rocmTree = callPackage ./rocm-tree.nix { };

  buildArtifact = callPackage ./build-artifact.nix {
    inherit lock gcc-prefix;
    lockDir = ../locks/cmake;
    python = therock-python;
  };

  build =
    family: name:
    buildArtifact {
      inherit name;
      attr = if perFamily.${name} then "${name}-${familyAttr family}" else name;
      src = sources.${stageOf artifacts.${name}.artifact_group};
      features = map feature ([ name ] ++ closureOf.${name});
      families = lib.optional (family != null) family;
      deps = map (d: if perFamily.${d} then byFamily.${family}.${d} else once.${d}) closureOf.${name};
      extraBuildInputs = extraInputs.${name} or [ ];
      extraFlags = extraFlags.${name} or [ ];
      extraEnv = extraEnv.${name} or { };
    };

  once = lib.genAttrs (builtins.filter (n: !perFamily.${n}) names) (build null);
  byFamily = lib.genAttrs families (
    family: lib.genAttrs names (n: if perFamily.${n} then build family n else once.${n})
  );
in
once
// lib.concatMapAttrs (
  family: set:
  lib.mapAttrs' (n: drv: lib.nameValuePair "${n}-${familyAttr family}" drv) (
    lib.filterAttrs (n: _: perFamily.${n}) set
  )
) byFamily
// lib.mapAttrs' (stage: drv: lib.nameValuePair "therock-source-${stage}" drv) sources
// {
  inherit therock-python gcc-prefix therock-graph;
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
}
