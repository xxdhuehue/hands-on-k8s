

---

name: update-architecture
description: Keep docs/architecture.md in sync with the codebase. Use whenever a change affects the design structure of the SNAPI services — new/changed REST endpoints, outbound integrations (Feign clients, URLs, auth), web components or host embeddings, database schema/entities/Flyway migrations, or entitlement/auth rules. Applies to any AI agent (GitHub Copilot, Devin, Claude, Cursor, Windsurf, etc.).
disable-model-invocation: false


Update Architecture Documentation

Overview

docs/architecture.md is the single source of truth for the SNAPI system
architecture. It contains Mermaid context, container, sequence, and ER diagrams
plus endpoint, persona, and configuration tables — all reverse-engineered from
the code in this repository.

This skill defines when and how to update it. It is tool-agnostic: any
AI coding agent or human contributor can follow the same procedure.

When to update (trigger conditions)

Update docs/architecture.md in the same pull request when your change does
any of the following:
Change	Sections likely affected
Add / remove / change a REST endpoint (controller, mapping, params, auth)	§5 API surface, §6 sequence diagrams, §3/§4 diagrams
Add or change an outbound integration (new Feign client, new external URL, different auth scheme)	§3 context diagram + external-connections table, §4 container diagram
Change request/response structure of a flow (new DTO field used in a flow, new validation step)	§6 sequence diagrams
Add / remove / rename a web component or change how it is embedded in a host (sop-footer, sop-dashboard)	§1 component table, §3/§4 diagrams
Change database schema (entity, JPA mapping, Flyway migration)	§7 ER diagram
Change entitlements, JWT claims, auth exceptions, or access rules	§2 personas, §5 access column, §4/§6 diagrams
Change scheduled jobs / housekeeping	§5 API surface, §6.4 sequence diagram
Add or remove a module/package in the monorepo	§1 component table, §3/§4 diagrams

A change that only touches internal implementation details (refactoring that
keeps the same contracts, bug fixes, test-only changes) does not require a
doc update. When in doubt, update — a stale diagram is worse than an extra one.

Required workflow

Follow these steps in order.

Step 1: Identify the delta

- List which trigger conditions above your change hits.
- Read docs/architecture.md and locate every section/diagram that mentions
- the affected element. Search the file for the endpoint path, class name,
- entity/table name, entitlement, or URL you are changing — update every
- occurrence, not just the first.

Step 2: Update the affected diagrams and tables

Rules for editing:

- Trace from source, never from assumptions. Every arrow, actor, field, and
- entitlement in a diagram must be verifiable in the code. If a behaviour is not
- implemented, do not draw it.
- Keep the Mermaid style already in use:
    - flowchart for context (C4 L1) and container (C4 L2) diagrams
    - sequenceDiagram with autonumber for flows
    - erDiagram for the data model
- Update the prose tables alongside diagrams so both stay consistent.
- Preserve existing section numbering; add new sections at the end of §6 for
- new flows rather than renumbering.

Step 3: Validate the diagrams

- Ensure every Mermaid block still renders. Validate locally only — e.g. with
- npx -y @mermaid-js/mermaid-cli, a local Markdown preview with Mermaid
- support, or an offline editor extension. Never paste diagram source into
- external/online renderers — project internals must not be sent to
- third-party services.
- Otherwise, carefully re-check syntax by hand: balanced subgraph/end,
- valid arrow syntax (-->, -.->), and no stray HTML.
- Cross-check each new/changed element against the code one final time
- (endpoints against @*Mapping annotations, URLs against *.properties /
- config JSON, entitlements against AuthService, tables against entities and
- Flyway migrations).

Step 4: Include the doc change in the same PR

- Commit docs/architecture.md together with the code change so the
- documentation never lags the implementation.
- Mention in the PR description which diagrams/tables were updated.

Common pitfalls

- Do not document planned-but-unimplemented features.
- Do not duplicate the full request/response schemas into the doc — link to
- snapi-backend/oneapi.yaml instead; keep diagrams at flow level.
- Do not introduce non-Mermaid diagram formats; GitHub and editors must render
- the file natively. (Mermaid sources can be imported into LucidChart if a
- native LucidChart board is needed.)
- GET /api/snapi/v2/settings/details, GET /api/snapi/v3/settings/link and
- the legacy v1 read endpoints have no entitlement check beyond
- authentication — keep the access table accurate rather than assuming uniform
- rules.
