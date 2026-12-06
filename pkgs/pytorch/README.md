# pytorch

The wheels of TheRock's `external-builds/pytorch` for one Python of
nixpkgs, built against TheRock's Python packages of ROCm installed for it
(`pkgs/rocm-sdk`). `rocm-python-wheels.forPytorch { python; rocmArch; }`
gives them as an attribute set: `triton`, `torch`, `torchvision`,
`torchaudio`, `apex` and `uccl`. They are locked for Python 3.14 so far.

`uccl` is experimental. TheRock's `external-builds/uccl` builds UCCL's
main branch without a pin, no TheRock CI job builds it, and AMD
publishes no UCCL wheel. ROCn builds main as of the TheRock 10.2 release
(`uccl-source.nix`). At that commit, UCCL's TheRock build does not
complete, and ROCn patches it:

- `uccl-rccl-quote-host-os-id.patch` quotes the OS name in the configure
  of UCCL's copy of RCCL, which reads `/etc/os-release`, missing in the
  Nix sandbox.
- `uccl-rdma-skip-musa-plugin.patch` leaves the MUSA plugin out of the
  RDMA library, since it needs the MUSA SDK.
- `uccl-ep-hip-launch.patch` launches the EP kernels with HIP's
  extensible launch API, which torch's hipify does not produce from the
  CUDA one.

The EP module gets the GPU targets of the other wheels. UCCL's container
gives it none, and it then builds for gfx942 alone.

The sources are at the commits of AMD's torch 2.15.0+rocm10.2.0 wheels,
which record them, since TheRock's tree pins none: `source.nix` is
ROCm/pytorch with its submodules, and `triton-source.nix` is ROCm/triton
at the commit that torch pins in `.ci/docker/ci_commit_pins/triton.txt`.
`hipified-source.nix` runs torch's `tools/amd_build/build_amd.py` over
the torch source, as TheRock's checkout does.

`wheel.nix` builds one wheel as TheRock's `build_prod_wheels.py` builds
it on Linux, with a build script in the wheel's source tree:

- `build-wheel-env.sh` sets the environment that `build_prod_wheels.py`
  gives every wheel build, with ROCm located by `python -m rocm_sdk`, and
  checks for GCC 13.3.
- `build-triton.sh` and `build-torch.sh` build triton and torch.
- `rocm-init.py` writes torch's `_rocm_init.py` from the preload list of
  `build_prod_wheels.py`.

Each wheel's Python build requirements are a pip-purifier environment
from `sources/<name>/requirements.txt` and `locks/pip-<name>-<tag>.json`.
What the build script downloads, triton's LLVM and NVIDIA's tools among
it, comes from `locks/cmake/<name>-<tag>.json`, which
`cmake-purifier lock -- bash <script>` writes in the wheel's
`passthru.lockShell`, and which cmake-purifier's `replayHook` replays in
the sandbox. triton's downloads include prebuilt programs that its build
runs; `triton-deps.sh` downloads them first, so that autoPatchelf can
give them the dynamic loader and libraries of the Nix build.
