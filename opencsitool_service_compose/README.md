# OpenCSITool service deterministic preset

This preset prepares a reusable Docker Compose runtime for the current
OpenCSITool latest-ready route. The PocBox verification source is upstream
`dev` at commit `7571836c3b941bab12564c2a4692a17dcd7a3b19`; BrainAFK still
builds from the source checkout selected by the scan.

Preset scope:

- source-built Java backend image from the selected checkout
- BrainAFK-owned compose stack with backend, MySQL, Redis, and PostgreSQL
- deterministic MySQL bootstrap from upstream `sql/*.sql`
- BrainAFK-managed minimal seed data for auth/session-dependent PoC replay
- dynamic localhost port assignment with `runtime-urls.json`
- patch, rebuild, restart, and re-verify workflows for phase5/repair

Out of scope by default:

- real GitCode OAuth credentials
- real email / Volcengine / LiteLLM proxy integrations
- production-identical business data or complete historical seed restoration
- reusing the upstream single-container `docker-compose.yml` unchanged

The preset intentionally replaces remote integrations with local or dummy values
so the stack is lightweight to share and still supports agent-driven code
modification, image rebuilds, service restarts, and health rechecks.

Runtime bootstrap details:

- `scripts/start-stack.sh` now starts sidecars first, applies upstream MySQL SQL
  files in lexical order, then applies BrainAFK-owned minimal seed data before
  starting `backend`
- `runtime-auth.json` and `runtime-auth.env` export a deterministic seeded login
  session (JWT + cookie header + seeded IDs) for standalone PoC experiments
- seeded records currently cover a minimal authenticated user plus representative
  `user_email`, `three_party_user_info`, `points`, `token`,
  `code_access_token`, `sync_repo_config`, and `market_repo`
- the latest route intentionally replays the top-level SQL migration whitelist
  plus the dev operation-log migrations, and does not blindly replay duplicate
  completed migrations under `sql/devDone/`

This is meant to make imported-report standalone PoC replay viable. It is still
not a guarantee that every historical finding has fully faithful production
state, especially findings that depend on real external GitCode/email flows or
rich `skill_security_scan` artifacts.
