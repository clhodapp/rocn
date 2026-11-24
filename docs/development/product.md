# Product

ROCn is a Nix build of AMD's ROCm stack that follows
[TheRock](https://github.com/ROCm/TheRock), AMD's CMake super-project that
builds ROCm from source.

## What it builds

- Each Linux artifact of TheRock's `BUILD_TOPOLOGY.toml` is a package: the
  compiler (`amd-llvm`), the runtime (`core-runtime`, `core-hip`), the math
  and ML libraries (`blas`, `fft`, `miopen` and the others), the
  communication libraries, the profilers and the debug tools.
- A target-specific artifact, and every artifact that depends on one, is
  built per GPU family: `gfx110X`, `gfx115X` and `gfx120X`, named
  `<artifact>-<family>`. Every other artifact is built once, for all three.
- A package holds the directories of its artifact, laid out as paths of
  TheRock's build tree.

## What it follows

ROCn follows TheRock's release tags (`therock-<major>.<minor>`). A move to
a new tag relocks the sources (`src/rocn-update`), the Python requirements
(`pip-purifier lock` into `locks/pip.json`) and each artifact
(`src/rocn-lock`).

## How it relates to TheRock

ROCn runs the TheRock CMake build, one artifact per derivation, with the
artifacts each one depends on in its build tree as prebuilt sub-projects.
It departs from TheRock in three places:

- The libraries TheRock bundles under `third-party/sysdeps` come from
  nixpkgs (`THEROCK_BUNDLE_SYSDEPS=OFF`).
- The nested submodules of TheRock's submodules are in the source trees,
  so no sub-project checks them out with git at configure time.
- `pkgs/default.nix` adds the dependencies between artifacts of one build
  stage that `BUILD_TOPOLOGY.toml` leaves out (`missingDeps`), since TheRock
  builds a stage in one run and ROCn builds each artifact alone.

## Not covered

- A merged ROCm tree, such as the `dist/rocm` tree of a TheRock build, and
  the Python wheels that TheRock publishes.
- Packages that replace nixpkgs' `rocmPackages` for other packages to
  build against.
- GPU tests.
