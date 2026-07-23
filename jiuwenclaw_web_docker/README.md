# JiuwenClaw Web Docker Preset

This resource backs the `jiuwenclaw_web_docker` deploy preset.

Users should only select the preset environment. Phase2 builds a Docker image
from the selected JiuwenClaw project checkout, prepares the frontend bundle and
Python package, initializes the workspace, and records a slim runtime contract
for phase5.

The phase5 service helper mounts the mutable checkout back to
`/app/jiuwenclaw`, so the builder exports the prepared `jiuwenclaw/web/dist`
directory from the image and remounts it read-only at runtime. This keeps PoC
source edits possible without hiding the already-built frontend bundle.

The runtime is intended for service-style PoCs against the JiuwenClaw web
service on container port `5173`. It is not a generic Python service preset.
