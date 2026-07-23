# openGauss openEuler Docker preset

This preset builds a reusable single-node openGauss runtime from the selected
project checkout and packages it as a Docker image for phase5 database-style
PoC work.

## What phase2 produces

- A deterministic Docker image tag recorded under `toolchain/default-image-tag`
- A runtime manifest at `environment_manifest.json`
- Helper scripts under `scripts/`:
  - `ensure-image.sh`
  - `run-service.sh`
  - `stop-service.sh`

## Build contract

- Builder base image: `openeuler/openeuler:24.03-lts`
- Default third-party binarylibs URL:
  `https://opengauss.obs.cn-south-1.myhuaweicloud.com/latest/binarylibs/gcc10.3/openGauss-third_party_binarylibs_openEuler_2403_x86_64.tar.gz`
- Override the binarylibs URL by setting
  `BRAINAFK_POCBOX_BUILDER_OPENGAUSS_BINARYLIBS_URL` before phase2 runs
- Override the Docker build timeout with
  `BRAINAFK_POCBOX_BUILDER_OPENGAUSS_BUILD_TIMEOUT_SECONDS`

## Phase5 usage

- Start a fresh container per finding
- Provide `OG_PASSWORD` on first boot
- Publish `5432/tcp` to a loopback host port
- Use the project checkout on the host for source inspection
- Use the container only as the execution runtime for `gsql` / `libpq` /
  TCP-driven PoCs
