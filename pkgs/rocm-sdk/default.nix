# SPDX-License-Identifier: MIT
#
# TheRock's Python packages of ROCm (rocm-python-wheels) installed for
# one Python: the `rocm` package and the rocm-sdk-core,
# rocm-sdk-libraries, rocm-sdk-devel, rocm-profiler and every
# rocm-sdk-device-<target> wheel, as `pip install rocm[libraries,devel]`
# with every device extra installs them. rocm_sdk expands the devel
# package's tarball into site-packages on first use, which the store
# does not allow later, so the install expands it.
{
  lib,
  stdenv,
  autoPatchelfHook,
  python,
  wheels,
  # TheRock's patchelf (therock-patchelf), which autoPatchelf runs.
  patchelf,
  # Library directories that files of the packages need and that a system
  # with TheRock's wheels provides: the OpenCL ICD loader for clinfo, and
  # the libpython of `python`.
  systemLibraryDirs ? [ ],
  # The other Pythons the packages have files for (THEROCK_DIST_PYTHON_EXECUTABLES):
  # each rocgdb-py<version> and Python binding built for one of them keeps
  # its libpython unresolved and loses the store paths of that Python that
  # its build compiled in, as on a system with only `python`.
  otherPythons ? [ ],
  removeReferencesTo,
  # Whether to install the host packages alone, without the
  # rocm-sdk-device-<target> wheels, for the trees of tree.nix. The run
  # paths inside the install are then relative to $ORIGIN, the files that
  # a tree copies go to the kpackLibs output (split-kpack.py), and the
  # files of the rocm-sdk-devel package to the devel output.
  hostOnly ? false,
  # The Python environment of TheRock's build tools (therock-python),
  # which the shebangs of the artifacts' scripts name; with hostOnly,
  # they name `python` instead (rewrite-shebangs.py).
  buildPython ? null,
  # Store paths that the files name only in their debug information, such
  # as the compilers of TheRock's build; with hostOnly, the install drops
  # the references (scrub-references.py).
  debugInfoPaths ? [ ],
}:
# A module of `python`, so that `python.withPackages` puts the packages'
# console scripts next to the interpreter, where rocm_sdk looks for them.
python.pkgs.toPythonModule (
  stdenv.mkDerivation {
    pname = "rocm-sdk-${lib.optionalString hostOnly "host-"}python${python.pythonVersion}";
    inherit (wheels) version;
    outputs = [
      "out"
    ]
    ++ lib.optionals hostOnly [
      "kpackLibs"
      "devel"
    ];
    dontUnpack = true;
    nativeBuildInputs = [
      patchelf
      autoPatchelfHook
      python
      python.pkgs.pip
      python.pkgs.setuptools
    ];
    # The libraries of nixpkgs that the artifacts link against without a run
    # path, as TheRock's CI image has them installed; autoPatchelf adds a run
    # path to each library a file needs that the packages do not provide.
    buildInputs = wheels.libraries;
    autoPatchelfIgnoreMissingDeps = map (p: "libpython${p.pythonVersion}.so*") otherPythons;
    # Apart from autoPatchelf, the files keep the run paths and symbols
    # TheRock's packager gave them.
    dontFixup = true;
    # The artifacts the wheels are made of, as inputs alone: the installed
    # files name store paths of their closures, such as the GCC prefix in
    # the clang configuration, which the compressed wheels hide from Nix's
    # reference scan. With the artifacts among the inputs, the install keeps
    # the paths its files name, and nothing else of the artifacts.
    ROCN_ARTIFACTS = wheels.artifacts;
    installPhase = ''
      runHook preInstall
      python -m pip install --no-index --no-deps --no-build-isolation \
        --no-cache-dir --no-compile --prefix $out \
        ${wheels}/rocm-${wheels.version}.tar.gz \
        ${if hostOnly then "$(ls ${wheels}/*.whl | grep -v /rocm_sdk_device_)" else "${wheels}/*.whl"}
      site=$out/${python.sitePackages}
      PYTHONPATH=$site python -c 'from rocm_sdk import _devel; print(_devel.get_devel_root())'
      patch -d $site -p1 -i ${./read-only-devel.patch}
      python ${./link-devel-mirrors.py} $site
      for dir in ${lib.escapeShellArgs systemLibraryDirs}; do
        addAutoPatchelfSearchPath "$dir"
      done
      autoPatchelf $out
      for other in ${lib.escapeShellArgs otherPythons}; do
        grep -rlF "$other" $out | while read -r f; do
          ${removeReferencesTo}/bin/remove-references-to -t "$other" "$f"
        done
      done
    ''
    + lib.optionalString hostOnly ''
      # The wheels' directory is named by pip's direct_url.json records and
      # by a run-path entry that the compiler wrapper of the wheels' build
      # gave the packager's launcher programs, for a lib directory that the
      # wheels do not have.
      grep -rlF ${wheels} $out | while read -r f; do
        ${removeReferencesTo}/bin/remove-references-to -t ${wheels} "$f"
      done
      python ${./rewrite-shebangs.py} $out ${python.interpreter} ${buildPython}
      python ${./scrub-references.py} ${patchelf}/bin/patchelf ${removeReferencesTo}/bin/remove-references-to \
        $out ${lib.escapeShellArgs debugInfoPaths}
      python ${./relative-runpaths.py} ${patchelf}/bin/patchelf $out $out
      python ${./runtime-runpaths.py} ${patchelf}/bin/patchelf $out
      python ${./split-kpack.py} ${patchelf}/bin/patchelf $out $kpackLibs
      # The files of the rocm-sdk-devel package: the expanded devel tree, the
      # rocm_sdk_devel module and its dist-info.
      mkdir -p $devel/${python.sitePackages}
      for entry in $site/_rocm_sdk_devel $site/rocm_sdk_devel $site/rocm_sdk_devel-*.dist-info; do
        mv "$entry" $devel/${python.sitePackages}/
      done
    ''
    + ''
      runHook postInstall
    '';
    passthru = {
      inherit wheels python;
    };
  }
)
