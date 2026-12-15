# SPDX-License-Identifier: MIT
#
# Builds one TheRock artifact with cmake-purifier's buildCMakeProject,
# from its lockfile locks/cmake/<attribute>.json, which records the downloads
# that building the artifact makes; the build replays them.
#
# The artifacts it depends on (`deps`, the whole closure) go into the
# build directory before the configure (prebuilt.sh). TheRock is then
# configured with the artifact and its dependencies enabled, and builds
# the target `artifact-<name>`. A build of several artifacts that TheRock
# builds in one tree (`artifacts`) builds the target of each. The output
# holds the artifact directories,
# `artifacts/<name>_<component>_<generic|family>`, laid out
# as paths of the build tree, so a later build copies them in the same
# way. The `stage` output holds the rest of the artifact's stage
# directories (stage-rest.py), which a dependent of the same TheRock
# build stage also gets, as it would in one build of the stage.
#
# An artifact without a lockfile evaluates to a derivation that fails
# and names the command that writes the lockfile, `rocn-lock
# <attribute>`. Either way, `passthru.lockShell` is the environment that
# command locks in: the build's toolchain and libraries, the dependency
# outputs, and the arguments of `cmake-purifier lock`.
{
  lib,
  mkShell,
  runCommand,
  cmake,
  ninja,
  git,
  pkg-config,
  jq,
  cmake-purifier,
  stdenv,
  # The GCC prefix that prebuilt.sh names in clang's config file.
  gcc-prefix,
  # The script that sets up an artifact build (prebuilt.sh) for the
  # compiler of pkgs/default.nix (pkgs/compilers.nix).
  prebuilt,
  # The Python environment of TheRock's requirements.txt
  # (therock-python).
  python,
  # Rust 1.95.0 (therock-toolchain), on PATH as in TheRock's CI image.
  rust,
  # The Pythons that the Python bindings build for (pkgs/default.nix).
  distPythons,
  patchelf,
  # The build tools and the EGL headers that TheRock's README has a
  # Debian or Ubuntu build install, beyond the compiler, CMake and Ninja.
  autoconf,
  automake,
  bison,
  flex,
  gfortran,
  libGL,
  libtool,
  perl,
  texinfo,
  xxd,
  lock,
  # The directory of the cmake-purifier locks, locks/cmake.
  lockDir,
}:
{
  name,
  # The artifacts the build builds: the artifact `name`, or several that
  # build in one tree.
  artifacts ? [ name ],
  # The attribute path in the package set, which names the lockfile.
  attr,
  src,
  features,
  families,
  deps,
  # Libraries this artifact alone needs beyond the shared ones below.
  extraBuildInputs ? [ ],
  # Configure flags this artifact alone gets, after the shared ones.
  extraFlags ? [ ],
  # Environment variables this artifact alone gets, in the lock run
  # and in the sandbox build.
  extraEnv ? { },
}:
let
  ownLockFile = lockDir + "/${attr}.json";
  # An artifact built per family records the same downloads for every
  # family: its lockfiles differ in the THEROCK_AMDGPU_FAMILIES flag and in
  # the contentHash over it. An artifact with no locks/cmake/<attr>.json
  # takes the lockfile of the same artifact for another family, the one
  # that records the most downloads, with this family's flag and the
  # contentHash that cmake-purifier computes (the SHA-256 of the
  # lockfile's JSON without it). A family whose build needs a download the
  # other family's lock run did not record fails on the missing file, and
  # gets a lock run.
  isFamilyFlag = lib.hasPrefix "-DTHEROCK_AMDGPU_FAMILIES=";
  familyFlag = lib.findFirst isFamilyFlag null flags;
  attrBase = lib.concatStringsSep "-" (lib.init (lib.splitString "-" attr));
  siblingLocks =
    if familyFlag == null then
      [ ]
    else
      map (n: lib.importJSON (lockDir + "/${n}")) (
        builtins.filter (
          n:
          n != "${attr}.json" && builtins.match "${lib.escapeRegex attrBase}-gfx[0-9A-Za-z]+\\.json" n != null
        ) (builtins.attrNames (builtins.readDir lockDir))
      );
  withFamilyFlag = l: map (f: if isFamilyFlag f then familyFlag else f) l.cmakeFlags;
  # Only a lockfile written with the flags of this build, but for the
  # family, serves; an older one records other flags.
  sibling = lib.findFirst (_: true) null (
    lib.sort (a: b: builtins.length a.artifacts > builtins.length b.artifacts) (
      builtins.filter (l: withFamilyFlag l == flags) siblingLocks
    )
  );
  derivedLock =
    let
      file = removeAttrs sibling [ "contentHash" ] // {
        cmakeFlags = withFamilyFlag sibling;
      };
    in
    file // { contentHash = "sha256:" + builtins.hashString "sha256" (builtins.toJSON file); };
  ownLocked = builtins.pathExists ownLockFile;
  # The lockfile's content, which the flag check reads.
  lockData =
    if ownLocked then
      lib.importJSON ownLockFile
    else if sibling != null then
      derivedLock
    else
      null;
  lockFile =
    if !ownLocked && sibling != null then
      builtins.toFile "${attr}.json" (builtins.toJSON derivedLock)
    else
      ownLockFile;
  locked = lockData != null;
  targets = map (a: "artifact-${a}") artifacts;
  pythonList = lib.concatMapStringsSep ";" (p: p.interpreter) distPythons;

  # The configure arguments, which the lock run records and the build
  # passes first.
  flags = [
    "-DTHEROCK_ENABLE_ALL=OFF"
    "-DTHEROCK_BUNDLE_SYSDEPS=ON"
    # The release version, which TheRock's CI passes; TheRock's default is
    # the string `git`.
    "-DTHEROCK_PACKAGE_VERSION=${lock.version}"
    # The Python versions the Python bindings build for, and those that
    # rocgdb embeds. TheRock's CI passes CPython 3.10 to 3.14
    # (build_tools/github_actions/manylinux_config.py); nixpkgs has 3.11
    # to 3.14.
    "-DTHEROCK_DIST_PYTHON_EXECUTABLES=${pythonList}"
    "-DTHEROCK_SHARED_PYTHON_EXECUTABLES=${pythonList}"
  ]
  # A target-neutral artifact gets no THEROCK_AMDGPU_FAMILIES, as the
  # generic stages of TheRock's CI do; an artifact built per family gets
  # its family. Both get every family of TheRock for the dist targets, as
  # the CI passes every family it builds to every stage
  # (build_tools/configure_stage.py), so the sub-projects that build for
  # the dist targets, such as hipDNN's integration tests, build for all
  # of them. The three groups cover all the targets of
  # cmake/therock_amdgpu_targets.cmake.
  ++ [ "-DTHEROCK_DIST_AMDGPU_FAMILIES=dcgpu-all;dgpu-all;igpu-all" ]
  ++ lib.optional (families != [ ]) "-DTHEROCK_AMDGPU_FAMILIES=${lib.concatStringsSep ";" families}"
  ++ map (f: "-DTHEROCK_ENABLE_${f}=ON") features
  # LLVM's links take several GB each; two at a time, with Flang's
  # compiles held to eight, keep the compiler build within memory.
  ++ [
    "-DLLVM_PARALLEL_LINK_JOBS=2"
    "-DFLANG_PARALLEL_COMPILE_JOBS=8"
  ]
  ++ extraFlags;

  # TheRock builds each sub-project with `cmake --build`, which reads
  # this from the environment; it caps the compile jobs of every
  # sub-build, in the lock run and in the sandbox.
  parallelLevel = "16";

  # nixpkgs' compiler wrapper adds hardening flags to each compile, such as
  # -D_FORTIFY_SOURCE=3 and -fstrict-flex-arrays=1, which change the code
  # and the warnings of the sub-projects that build with -Werror, as
  # rocjitsu's tests do. TheRock's CI compiler adds none, so neither does
  # the wrapper here, in the lock run or in the sandbox.
  hardeningDisable = [ "all" ];

  # Read by prebuilt.sh, in the lock run and in the sandbox.
  prebuiltEnv = {
    ROCN_FILESET_TOOL = "${src}/build_tools/fileset_tool.py";
    ROCN_GCC_PREFIX = "${gcc-prefix}";
    ROCN_RUNTIME_LIBDIRS = lib.concatStringsSep ":" gcc-prefix.runtimeLibDirs;
    ROCN_TRIPLES = lib.concatMapStringsSep " " (cpu: "${cpu}-unknown-linux-gnu") (
      [ stdenv.hostPlatform.parsed.cpu.name ]
      ++ lib.optionals stdenv.hostPlatform.isx86_64 [
        "i386"
        "i686"
      ]
    );
    ROCN_DYNAMIC_LINKER = stdenv.cc.bintools.dynamicLinker;
  };

  # The search paths of the libraries in buildInputs, for the compilers
  # that read them from the environment rather than from Nix's
  # cc-wrapper, as the clang that TheRock builds does: headers in CPATH,
  # libraries in LIBRARY_PATH, and a run path to each library directory
  # in LDFLAGS, which CMake reads when each sub-project configures. They
  # stay in the build, so the installed clang names none of them.
  searchPaths = {
    CPATH = lib.makeSearchPathOutput "dev" "include" buildInputs;
    LIBRARY_PATH = lib.makeLibraryPath buildInputs;
    LDFLAGS = lib.concatMapStringsSep " " (dir: "-Wl,-rpath,${dir}") (
      lib.splitString ":" (lib.makeLibraryPath buildInputs)
    );
  };

  nativeBuildInputs = [
    ninja
    patchelf
    rust
    git
    pkg-config
    python
    autoconf
    automake
    bison
    flex
    gfortran
    libtool
    perl
    texinfo
    xxd
  ];
  # TheRock builds the other system libraries it uses itself, under
  # third-party/sysdeps, which the sysdeps artifacts hold.
  buildInputs = [
    libGL
  ]
  ++ extraBuildInputs;

  lockShell = mkShell (
    {
      name = "rocn-lock-${name}";
      packages = nativeBuildInputs ++ [
        cmake
        cmake-purifier.cmake-purifier
        jq
      ];
      inherit buildInputs;
      inherit hardeningDisable;
      ROCN_ATTR = attr;
      ROCN_SRC = src;
      ROCN_TARGETS = lib.concatStringsSep " " targets;
      ROCN_PREBUILT = prebuilt;
      ROCN_DEPS = lib.concatStringsSep " " deps;
      ROCN_FLAGS = builtins.toJSON flags;
      # The generator of the sandbox build, set in the environment, which
      # the lockfile does not record.
      CMAKE_GENERATOR = "Ninja";
      CMAKE_BUILD_PARALLEL_LEVEL = parallelLevel;
      inherit (prebuiltEnv)
        ROCN_FILESET_TOOL
        ROCN_GCC_PREFIX
        ROCN_RUNTIME_LIBDIRS
        ROCN_TRIPLES
        ROCN_DYNAMIC_LINKER
        ;
      inherit (searchPaths) CPATH LIBRARY_PATH LDFLAGS;
    }
    // extraEnv
  );

  passthru = {
    inherit name families lockShell;
    # For an artifact with no locks/cmake/<attribute>.json, the lockfile
    # derived from that of another family, as that file would hold it;
    # null otherwise.
    derivedLockFile =
      if !ownLocked && sibling != null then
        {
          name = "${attr}.json";
          text = builtins.toJSON derivedLock;
        }
      else
        null;
    # The libraries the artifact links against, for rocm-tree.nix.
    libraries = buildInputs;
    # The attribute that names the lockfile, and its state: `locked`,
    # `stale` (locked with other configure flags) or `unlocked` (no
    # lockfile). The check `locks` reads both at evaluation time.
    lockAttr = attr;
    lockState =
      if !locked then
        "unlocked"
      else if staleFlags then
        "stale"
      else
        "locked";
  };

  # Both placeholders have the outputs of the build, so that a dependent
  # evaluates against them.
  placeholderAttrs = {
    inherit passthru;
    outputs = [
      "out"
      "stage"
    ];
  };
  unlocked = runCommand "therock-${name}-${lock.version}-unlocked" placeholderAttrs ''
    echo "rocn: ${attr} has no lockfile; run rocn-lock ${attr}" >&2
    exit 1
  '';

  # The sandbox build configures with the flags the lockfile records, so a
  # lockfile written with other flags than these would build the artifact
  # as it was configured then.
  staleFlags = locked && lockData.cmakeFlags != flags;
  stale = runCommand "therock-${name}-${lock.version}-stale" placeholderAttrs ''
    echo "rocn: ${attr} was locked with other configure flags; run rocn-lock ${attr}" >&2
    exit 1
  '';
in
if !locked then
  unlocked
else if staleFlags then
  stale
else
  (cmake-purifier.buildCMakeProject (
    {
      pname = "therock-${name}";
      inherit (lock) version;
      inherit src lockFile;
      inherit nativeBuildInputs buildInputs;
      cmakeBuildDir = "build";
      # TheRock needs Ninja: a custom command of one directory is the
      # dependency of a target in another, which Makefiles do not follow.
      # The lock run sets the same generator in lockShell.
      CMAKE_GENERATOR = "Ninja";
      CMAKE_BUILD_PARALLEL_LEVEL = parallelLevel;
      inherit (prebuiltEnv)
        ROCN_FILESET_TOOL
        ROCN_GCC_PREFIX
        ROCN_RUNTIME_LIBDIRS
        ROCN_TRIPLES
        ROCN_DYNAMIC_LINKER
        ;
      inherit (searchPaths) CPATH LIBRARY_PATH LDFLAGS;
      # An artifact is a slice of one TheRock tree: its symbolic links and
      # $ORIGIN-relative RPATH entries name files in the slices of other
      # artifacts, which resolve once the slices are put together. Shrinking
      # the RPATHs would drop those entries, and TheRock's packaging notes
      # that stock patchelf corrupts libraries split per GPU target.
      dontCheckForBrokenSymlinks = true;
      dontPatchELF = true;
      # stdenv replaces each config.guess and config.sub of the source with
      # a newer copy, which names x86_64 Linux x86_64-pc-linux-gnu; LLVM's
      # copy, from which it takes its host and default target, names it
      # x86_64-unknown-linux-gnu, as in TheRock's builds.
      dontUpdateAutotoolsGnuConfigScripts = true; # The CMake setup hook passes -DBUILD_TESTING=OFF to a build without
      # doCheck, and TheRock takes THEROCK_BUILD_TESTING from BUILD_TESTING,
      # which include(CTest) turns on in the lock run. The tests build, as
      # in TheRock's CI; the sandbox, with no GPU, does not run them.
      cmakeFlags = [ "-DBUILD_TESTING=ON" ];
      inherit hardeningDisable;
      outputs = [
        "out"
        "stage"
      ];
      preConfigure = ''
        # cargo writes its registry cache under CARGO_HOME, which the
        # sandbox has no home directory for.
        export CARGO_HOME=$TMPDIR/cargo-home
        bash ${prebuilt} build ${lib.escapeShellArgs deps}
      '';
      buildPhase = ''
        runHook preBuild
        cmake --build . --target ${lib.concatStringsSep " " targets} --parallel "$NIX_BUILD_CORES"
        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        mkdir -p $out/artifacts
        # An artifact may hold nothing.
        for dir in ${lib.concatMapStringsSep " " (a: "artifacts/${a}_*") artifacts}; do
          # TheRock writes a fingerprint file beside each artifact directory.
          if [ -d "$dir" ]; then cp -r "$dir" $out/artifacts/; fi
        done
        python3 ${./stage-rest.py} . $out $stage
        bash ${./drop-build-rpaths.sh} $out "$NIX_BUILD_TOP"
        bash ${./drop-build-rpaths.sh} $stage "$NIX_BUILD_TOP"
        runHook postInstall
      '';
      inherit passthru;
    }
    // extraEnv
  )).packages."therock-${name}"
