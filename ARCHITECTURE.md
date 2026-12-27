# valuein — architecture map

> One screen: what this repository is for, where it sits in the Valuein platform, how it works,
> and where things live. **Purpose, goals and guardrails mirror `CLAUDE.md`** — when one changes,
> change the other in the same PR. Volatile numbers live in the source they name, never here.

## Purpose

`github.com/valuein/valuein` is the public-facing docs, examples, and MCP-registry manifest for Valuein — the landing page a prospective user hits from PyPI, Smithery, or a Show HN post. Its readers are analysts, quants, AI agents and integrators learning what Valuein ships, plus the public MCP registry, which is fed from `server.json`. It contains no SDK, no MCP server and no product tests (`tests/` checks the docs, the gates and the public scripts), and it only documents what has already shipped.

## Goals

| Goal | How this repo delivers it | Where to verify |
|---|---|---|
| Be the front door: a reader gets from landing page to live data without a token | `README.md` quickstart; every example runs on the sample tier with no API key | `uv run python examples/python/getting_started.py` |
| Examples double as the smoke test for the published SDK | Standalone `examples/python/*.py` that `import valuein_sdk`; most pair with a numbered notebook in `examples/notebooks/` (index: `examples/README.md`) | `getting_started.py` runs clean on the sample tier → the SDK release is healthy |
| The public MCP docs say exactly what the live server does (tool inputs, outputs, paging, error contract) | `scripts/sync_mcp_manifest.py` renders the `GEN:` blocks of `docs/MCP_TOOLS.md` and `AGENTS.md` from the live manifest; `doc-integrity.yml` runs `--check` on every push and PR | `uv run python scripts/sync_mcp_manifest.py --check` |
| The public MCP registry advertises exactly the version production serves | `sync-mcp-manifest.yml` rewrites `server.json` from the live Worker manifest; `publish-mcp.yml` verifies the registry serves it | `uv run python scripts/check_registry_sync.py --check` |
| Tools hidden until their launch never reach the registry | The publish guard in `scripts/sync_mcp_manifest.py` (`HIDDEN_TOOLS`) refuses the sync and the publish, exit 3, nothing written | `uv run --with pytest pytest tests -q` |
| Public docs say what the data means, not how it is produced, and never inflate accuracy | `doc-integrity.yml` IP-leak gate, `scripts/public_text_gate.py` and the accuracy-drift gate on every push and PR | `uv run python scripts/public_text_gate.py`; `docs/accuracy/baseline.json` |
| The data catalog mirrors the live manifest's canonical concept list | `scripts/generate_catalog.py` fetches the concepts from the live manifest (ratios are inline) and writes `docs/data_catalog.{md,json}` + `DATA_CATALOG.xlsx` | `uv run python scripts/generate_catalog.py`, then diff `docs/` |
| Every example preserves PIT and survivorship discipline | `filing_date <= trade_date`, delisted entities kept, membership via `references.cik = index_membership.cik` | `CLAUDE.md` "Data primer"; `examples/python/pit_factor_dataset.py` |

## Where it sits

Only public surfaces are shown. One Stripe-issued Bearer token unlocks every channel at the user's tier; plan details are read live from `https://data.valuein.biz/v1/plans`, never copied here.

```mermaid
flowchart TB
  E["SEC EDGAR filings"] --> D["Valuein data platform - Parquet on Cloudflare R2"]
  D --> S["Python SDK - pip install valuein-sdk"]
  D --> M["MCP server - mcp.valuein.biz/mcp"]
  D --> B["Bulk Data API - data.valuein.biz"]
  D --> F["Web dashboard and Workspace - valuein.biz"]
  S -->|"documented after it ships"| H["valuein public hub - README, docs, examples, server.json"]
  M --> H
  B --> H
  F --> H
  H -->|"server.json"| R["MCP registry - registry.modelcontextprotocol.io"]
  H --> U["analysts, quants, AI agents, integrators"]
  R --> U
  classDef here fill:#ffe9a8,stroke:#b8860b,stroke-width:2px,color:#000
  class H here
```

## How it works

```mermaid
flowchart LR
  W["MCP Worker prod deploy"] -->|"repository_dispatch mcp-manifest-updated"| S["sync-mcp-manifest.yml"]
  N["nightly cron 03:00 UTC"] -->|"backstop"| S
  L["live Worker manifest.json"] -->|"read"| S
  K["check_registry_sync.py - registry vs live Worker"] -->|"publish only if the registry is stale"| S
  S -->|"rewrite and commit to main"| J["server.json + README counts"]
  J -->|"workflow_call with the pushed SHA"| P["publish-mcp.yml"]
  P -->|"mcp-publisher publish, then verify served"| R["registry.modelcontextprotocol.io"]
  D["live R2 manifest: standard_concepts"] -->|"fetch"| G["scripts/generate_catalog.py"]
  G -->|"regenerate"| C["docs/data_catalog md json xlsx"]
  B["docs/accuracy/baseline.json"] -->|"pins README and docs/accuracy percentages"| I["doc-integrity.yml on every push and PR"]
  A["every tracked file"] -->|"IP-leak grep and public_text_gate.py"| I
  classDef here fill:#ffe9a8,stroke:#b8860b,stroke-width:2px,color:#000
  class S,P,G,I here
```

- Registry publishing is fully automatic with no approval step: a prod deploy of the Worker dispatches to this repo, the bot rewrites `server.json` + README counts from the live manifest, commits, and republishes.
- The nightly publish is gated on the registry being stale (`check_registry_sync.py`), never on a repo diff — a diff gate stays green forever once one publish fails, because `server.json` is already correct.
- The sync commit uses `GITHUB_TOKEN`, so the `push` trigger on `publish-mcp.yml` never fires for it; the sync calls publish directly via `workflow_call`, passing the SHA it just pushed.
- `doc-integrity.yml` fails on a scrubbed signal name in any tracked file, on a text that says how the data is produced (`scripts/public_text_gate.py`), and on any `NN.NN%` in `README.md` or `docs/accuracy/*` that drifts from `docs/accuracy/baseline.json` beyond the gate's tolerance.

## Map of the code

| Path | What lives there | Change it when |
|---|---|---|
| `README.md` | Public landing page: quickstart, channels, plans, data model, recipes by role | A channel, plan or data-model fact changes upstream — tool counts are bot-written, never hand-edit them |
| `AGENTS.md` · `CONTRIBUTING.md` | Agent-facing and human-facing conventions (install snippet, `run_template` kwargs-only rule, agent payment rail, MPP) | The public API, default tiers, install commands or example conventions change — update both together |
| `docs/` | `METHODOLOGY.md`, `COMPLIANCE_AND_DDQ.md`, `MCP_TOOLS.md`, `QUERY_COOKBOOK.md`, `WORKSPACE_GUIDE.md`, `SDK_USE_CASES.md`, `AGENT_ECONOMY_RAIL.md`, `schema.json`, data catalog (md / json / xlsx) | The shipped product surface changes; `schema.json` is updated here LAST, after a schema change is live |
| `docs/accuracy/` | `baseline.json` (the measured accuracy figures), `identities.json`, `methodology.md`, `README.md` | `baseline.json`: never by hand, it comes from a production run. `identities.json` and `scripts/accuracy/accuracy_check.sql` (the standard equations, and the script that tests them) change together |
| `examples/python/` | Standalone scripts that `import valuein_sdk`, one concept each, sample tier, no token | The SDK publishes a new public method or template — add an example that exercises it |
| `examples/notebooks/` | `NN_`-numbered learning path, committed with outputs executed on the sample tier (Colab-ready) | The paired script changes — same PR |
| `scripts/generate_catalog.py` | Catalog generator: concept names come from the live manifest, ratios are the inline `RATIOS` | A ratio changes, or an upstream concept change is live in the manifest (re-run it) |
| `scripts/public_text_gate.py` | The gate for texts that say how the data is produced; both generators cut such parts out with it | A new kind of internal detail has to stay out, or a phrase has to stay in (`ALLOWED`, with its reason) |
| `scripts/sync_mcp_manifest.py` · `scripts/check_registry_sync.py` | The bot's rewrite step (server.json, README summary, the generated MCP docs blocks; `--check`: exit 1 stale, 3 guard refused, 4 manifest lacks the agent contract), and the registry-vs-live-Worker drift check (`--check`: exit 1 drift, 2 indeterminate) | Diagnosing registry or docs drift; the Worker manifest shape changes |
| `server.json` | MCP registry manifest: `biz.valuein/mcp` (namespace proven by a DNS TXT record on valuein.biz; the old `io.github.valuein/mcp-sec-edgar` is deprecated) at `https://mcp.valuein.biz/mcp` | Never by hand — written by `sync-mcp-manifest.yml` |
| `.github/workflows/` · `.github/ISSUE_TEMPLATE/` | The three workflows below; issue forms for data-quality report, feature request, outage, question | A gate or the publishing flow changes; support intake changes |

## Runs on its own

| Workflow | Trigger | What it does |
|---|---|---|
| Doc integrity (`doc-integrity.yml`) | every `push` and `pull_request`; `workflow_dispatch` | IP-leak gate (greps every tracked file for scrubbed signal names) + public-text gate (`scripts/public_text_gate.py`) + accuracy-drift gate (`README.md`, `docs/accuracy/*`) against `docs/accuracy/baseline.json` + the tests in `tests/` + generated-docs drift (`sync_mcp_manifest.py --check` against the live manifest) |
| Sync MCP manifest (`sync-mcp-manifest.yml`) | `repository_dispatch` `mcp-manifest-updated` from a Worker prod deploy; cron 03:00 UTC nightly (backstop); `workflow_dispatch` | Rewrites `server.json`, README counts and the generated MCP docs blocks (`docs/MCP_TOOLS.md`, `AGENTS.md`) from the live Worker manifest, commits to `main`, calls the publish workflow when the registry is stale; refuses (exit 3, nothing written) if the manifest exposes a hidden tool or cannot be judged, and (exit 4) if it lacks the agent-contract fields |
| Publish to MCP Registry (`publish-mcp.yml`) | `workflow_call` from the sync (normal path); `push` to `main` touching `server.json` (human fallback); `workflow_dispatch` | Runs the same guard first (exit 3 stops the job), installs `mcp-publisher`, logs in via OIDC, publishes `server.json`, then verifies the registry serves that version; runs are serialised because registry versions are immutable |

All three are runnable by hand via `workflow_dispatch`.

## Guardrails

- This repo is always updated LAST — it documents what already shipped, and updating it ahead of a release is a silent lie to the public.
- Never bump or hand-edit `server.json`, and never gate its publish on a review: the bot writes version and counts from the live Worker manifest, and a hand edit races it on an immutable registry version.
- Never reintroduce a scrubbed proprietary signal name in any tracked file — the IP-leak gate fails the build. This repo is PUBLIC: nothing internal or unannounced, and no text that says how the data is produced.
- Never hardcode an accuracy percentage that is not taken from the current `docs/accuracy/baseline.json` — the accuracy-drift gate fails the build.
- No product source code, no product tests, no `pyproject.toml` here.
- Examples: scripts `snake_case.py`, notebooks `NN_snake_case.ipynb`; scripts under 150 lines, one concept per file, standalone on the sample tier, no hardcoded API keys, bucket names or internal URLs; a script and its paired notebook change in the same PR.
- No CUSIPs anywhere (licensing risk) — use FIGI and LEI.
- Always `uv run python …`, never bare `python`; run `ruff` check + format on `examples/` and `scripts/` before a PR.
- Third-party index trademarks: keep the keys (`SP500`, tier `sp500`); plain-text descriptive mentions of an index are allowed (membership dates are facts), but never an index name as a plan, product or listing name (the free tier is "Benchmark"), no logos, no implied endorsement or licence, never claim data from an index provider; the notice appears once per page naming an index; name SEC sources concretely (N-PORT / N-CSR, 8-Ks, Form 25 / 15), never a website.

## Fragile edges

| If you change this here | It breaks this elsewhere |
|---|---|
| `server.json` by hand (version or counts) | The registry publish — versions are immutable, so whichever publish loses the race fails on an already-published version, and the registry can end up advertising a version nobody serves |
| Re-running `scripts/generate_catalog.py` before the upstream export that adds or renames a concept is live | `docs/data_catalog.{md,json}` and `DATA_CATALOG.xlsx` describe concepts that `fact.standard_concept` does not carry (the concept list is whatever the live manifest exposes) |
| Any `NN.NN%` in `README.md` or `docs/accuracy/*` | `doc-integrity.yml` — the figure must come from `docs/accuracy/baseline.json`, which is regenerated from a production run outside this repo |
| `docs/schema.json` (path or contents) | The published URL agents fetch (`…/raw/main/docs/schema.json`); the SDK and MCP read the live R2 manifest at runtime, so a stale copy here misleads readers, not code |
| An example's SDK calling convention (`run_template` kwargs-only, `run_query`) | Nothing here tests it, and a broken example is a broken smoke test for every new user |
| What `scripts/sync_mcp_manifest.py` expects of the Worker's `manifest.json` (`agent_contract.markdown`; per tool `inputs`, `output_fields`, `paging`) | The nightly and dispatched sync and every PR's `mcp-docs-in-sync` check — a missed dispatch is covered by the cron, a changed manifest shape fails loudly (exit 4) until the script follows |
| A hand edit inside a `GEN:` block of `docs/MCP_TOOLS.md` or `AGENTS.md` | `mcp-docs-in-sync` fails the PR (`change_owns_drift`), and the sync that the merge starts overwrites the edit |
| An MCP deploy, or a merged generator change, leaves the generated docs behind the live manifest | Not the open PRs' fault: `--check --base` reports it and passes; `sync-mcp-manifest.yml` regenerates on the deploy's dispatch, on the push to `main` and at 03:00 UTC |

## Read next

- `CLAUDE.md` — working rules for agents and humans
- `README.md` — the public landing page: quickstart, channels, plans, data model, recipes by role
- `AGENTS.md` — the agent-facing analogue of `CONTRIBUTING.md`: canonical install snippet, MCP endpoint, agent payment rail (MPP), authoritative URLs
- `CONTRIBUTING.md` — rules for contributing an example or notebook
- `docs/accuracy/README.md` — the measured accuracy, what it means, and the script that tests the standard equations
