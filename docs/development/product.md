# Product

ROCn is a Nix build of AMD's ROCm stack that follows
[TheRock](https://github.com/ROCm/TheRock), AMD's CMake super-project
that builds ROCm from source.

## What it builds

- Each Linux artifact of TheRock's `BUILD_TOPOLOGY.toml` is a package:
  the compiler (`amd-llvm`), the runtime (`core-runtime`, `core-hip`),
  the math and ML libraries (`blas`, `fft`, `miopen` and the others),
  the communication libraries, the profilers and the debug tools.
- A target-specific artifact, and every artifact that depends on one, is
  built per GPU family, named `<artifact>-<family>`, for the fourteen
  families of TheRock listed in the README. Every other artifact is
  built once, for every family.
- TheRock's Python packages of ROCm and the wheels of its
  `external-builds/pytorch` (`pkgs/pytorch`) and `external-builds/jax`
  (`pkgs/jax`), built once for every GPU target, and the split of the
  ROCm packages, torch and torchvision into host packages and a device
  package for each target. The `pythonOverrides` of `rocn.<family>`
  installs them with the device packages of its targets.
- A package holds the directories of its artifact, laid out as paths of
  TheRock's build tree.

## What it follows

ROCn follows TheRock's release tags (`therock-<major>.<minor>`). A move
to a new tag relocks the sources (`src/rocn-update`), the Python
requirements (`pip-purifier lock` into `locks/pip.json`) and each
artifact (`src/rocn-lock`).

## How it relates to TheRock

ROCn runs the TheRock CMake build, one artifact per derivation, with the
artifacts each one depends on in its build tree as prebuilt
sub-projects. It departs from TheRock in two places:

- The nested submodules of TheRock's submodules are in the source trees,
  so no sub-project checks them out with git at configure time.
- `pkgs/default.nix` adds the dependencies between artifacts of one
  build stage that `BUILD_TOPOLOGY.toml` leaves out (`missingDeps`),
  since TheRock builds a stage in one run and ROCn builds each artifact
  alone.

## Not covered

- Packages that replace nixpkgs' `rocmPackages` for other packages to
  build against.
- GPU tests in the repository.
