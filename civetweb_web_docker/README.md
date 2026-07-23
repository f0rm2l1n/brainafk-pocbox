# CivetWeb web deterministic preset

This preset prepares a reusable Docker image for the `civetweb` bench target
checkout at commit `d7ba35bbb649209c66e582d5a0244ba988a15159` and validates an
AddressSanitizer-enabled standalone web server path with a writable mounted
workspace.

Preset scope:

- standalone CivetWeb HTTP service on port `8080`
- upstream `make TEST_ASAN=1 build` rebuilds under `/workspace/code`
- ASAN runtime configuration for phase5/repair containers
- restart and re-verify workflows through managed runtime helpers
- lightweight static verification content under `/workspace/runtime-www`

Out of scope by default:

- HTTPS certificate bootstrap
- `WITH_WEBSOCKET=1` feature variants
- embedding/library-only integration flows
- CMake-first build variants

The preset is intentionally focused and portable: phase2 prepares the toolchain
image and validates ASAN HTTP startup, while phase5/repair mount the live
workspace, rebuild in place with CivetWeb's `TEST_ASAN=1` Makefile path, restart
the service, and verify over the emitted localhost URL.
