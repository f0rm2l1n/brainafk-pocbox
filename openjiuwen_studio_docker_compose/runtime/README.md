# openJiuwen Studio Compose Runtime

This preset materializes a reusable compose runtime scaffold for phase2/phase5.

- `compose.yaml` uses dynamic host-port bindings through `.env.runtime`
- `.env.runtime.example` is written by the phase2 materializer from the validated source checkout
- `scripts/start-stack.sh` writes `.env.runtime` and `runtime-urls.json`
- `scripts/stop-stack.sh` shuts the compose project down with `down -v`
- `scripts/health-check.sh` validates the published service endpoints

The runtime contract is source-driven:

- phase2 validates the selected local checkout
- phase2 records that checkout's `HEAD` commit in the manifest
- image tags are generated from that checkout and written into `.env.runtime.example`
