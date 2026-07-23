# JiuwenSwarm Enterprise Web Docker Preset

This resource backs the `jiuwenswarm_enterprise_web_docker` deploy preset.

Users should only select the preset environment. Phase2 builds a Docker image
from the selected JiuwenSwarm enterprise checkout, prepares the enterprise
frontend bundle and Python package, and records a slim runtime contract for
phase5. The generated runtime helper initializes the per-finding workspace
before launching the service.

The runtime is intended for service-style PoCs against the JiuwenSwarm
enterprise web service on container port `5173`. It is not a generic Python
service preset.
