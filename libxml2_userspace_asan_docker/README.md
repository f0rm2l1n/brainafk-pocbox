# libxml2 userspace ASAN deterministic preset

This preset prepares a reusable Docker toolchain image for the `libxml2`
checkout and validates that the selected source tree can complete the default
Git-tree Autotools ASAN configure/build flow inside that image.

Preset scope:

- userspace Autotools rebuilds under `/workspace/code`
- ASAN-enabled out-of-tree builds under `/workspace/build/asan`
- `xmllint` smoke execution after rebuild
- mounted-workspace phase5 and repair validation

Out of scope by default:

- Python bindings
- readline/history-enabled shell builds
- ICU or zlib feature variants
- fuzz-specific targets and libFuzzer workflows

The preset intentionally follows libxml2's upstream Git-tree flow through
`./autogen.sh` and keeps optional dependency-heavy features disabled so phase2
can deterministically confirm the core userspace ASAN toolchain on a normal
Docker host.
