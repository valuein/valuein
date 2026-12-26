# CLAUDE.md

Public hub of Valuein: docs, examples, notebooks, MCP-registry manifest; no SDK, MCP, pipeline or app code. Cross-repo rules and approvals live in `~/.claude/CLAUDE.md`. Every rule below names the code or test that makes it true; if the code moves, fix the rule. Repo map: `ARCHITECTURE.md` (its purpose, goals and guardrails mirror this file: change both in one PR).

⚠️ PUBLIC repo: nothing internal or unannounced (tokens, infrastructure ids, customer data, unshipped products). The SDK, MCP, pipeline and infrastructure repos are private: never link them (`CONTRIBUTING.md` "What goes here vs. upstream"). Updated LAST: it documents what shipped.

## Read before you touch (on demand, not auto-loaded)

| Touching | Read first |
|---|---|
| `server.json`, any `GEN:` block (README `mcp-summary`; `docs/MCP_TOOLS.md` `agent-contract` / `mcp-tool-reference` / `mcp-prompts` / `mcp-resources`; AGENTS.md `agent-contract`), registry publish | header comments of `.github/workflows/sync-mcp-manifest.yml` + `publish-mcp.yml`; docstrings of `scripts/sync_mcp_manifest.py`, `scripts/check_registry_sync.py` |
| A public number or accuracy claim, `docs/accuracy/*` | `docs/accuracy/README.md`, `docs/accuracy/baseline.json` (`_definition`, `measured_at`) |
| An example or notebook | `CONTRIBUTING.md` "Examples — contribution rules", `docs/QUERY_COOKBOOK.md` |
| `docs/schema.json`, the data catalog | `scripts/generate_catalog.py` docstring; `data-pipeline:parquet_schema.py` (authoritative) |

## Stack & layout

- Docs, examples and CI only: no pyproject, no app code; `tests/` holds only the publish guard and the generated-docs rendering tests.
- `examples/proof/` is the self-serve proof kit (look-ahead audit, survivorship check, lineage; `tests/test_proof_kit.py` pins it; the marketing repo mirrors its logic in `src/marketing_os/proof/`, change both together).
- `README.md` · `AGENTS.md` · `CONTRIBUTING.md` · `docs/` (guides, `schema.json`, data catalog, `accuracy/`) · `examples/python/` + `examples/notebooks/` · `scripts/` · `server.json`.
- Four channels, one Bearer token: SDK (PyPI `valuein-sdk`), MCP, Bulk Data API, web dashboard (no Excel/Power Query channel). Plans, prices, limits: `cloudflare:shared/plans.ts`, live `https://data.valuein.biz/v1/plans`; never copy them.

## Commands — run off the dev box (`~/.claude/CLAUDE.md`)

```bash
# always uv run, never bare python; no ruff config is checked in, so pass the line length (CONTRIBUTING.md: 100)
uv run ruff check examples/ scripts/ --fix --line-length 100 && uv run ruff format examples/ scripts/ --line-length 100
uv run --with 'pytest>=8,<10' --with pandas --with 'duckdb>=1.4,<2' pytest tests -q            # publish guard, as in CI
uv run python scripts/generate_catalog.py                # network; rewrites docs/data_catalog.{md,json} + DATA_CATALOG.xlsx
uv run python scripts/sync_mcp_manifest.py --check       # exit 1 stale, 3 publish guard refused, 4 manifest lacks agent contract
MCP_MANIFEST_PATH=/path/to/manifest.json uv run python scripts/sync_mcp_manifest.py   # render from an explicit file (beats the sibling + URL)
uv run python scripts/check_registry_sync.py --check     # exit 1 registry drift, 2 indeterminate
```

## Branches, CI, deploy

- Branch `feat|fix|docs/short-description` from `main`, PR to `main`, squash merge, conventional commits; never push to `main` (only the sync bot does). There is no deploy: a merge is public at once and the registry publish is the only release.
- `.github/workflows/doc-integrity.yml` (every push/PR, `workflow_dispatch`):
  - IP-leak: greps EVERY tracked file for the proprietary-signal denylist `factor_scores|earnings_signals|composite_rank|eps_trend_est`; only lines quoting that exact string are exempt (the published tool `get_earnings_signals` passes). ⚠️ Never regenerate `docs/schema.json` wholesale from `data-pipeline:parquet_schema.py` (the gate says so).
  - Generated-docs drift (`mcp-docs-in-sync` job): `sync_mcp_manifest.py --check --base origin/main` against the live manifest. It fails only on drift the change owns (`change_owns_drift`): it edits the generator, or a generated region (a `GEN:` span, `server.json` `version`/`tools_summary`), and does not ship what the live manifest renders. Drift from an MCP deploy is reported and passes: the sync bot commits it. Skipped on pushes to `main` (the same push runs the sync); `workflow_dispatch` is strict. Exit 3/4 fail whatever the base (`tests/test_drift_ownership.py`).
  - Accuracy drift: any `NN.NN%` (two decimals, 50 to 100) in `README.md` or `docs/accuracy/*.{md,json}` must sit within 1 pt of `baseline.json` `overall`, `modern_2010_onward` or `unstandardized_facts` (pre-2010 is deliberately excluded). Whole-number percents are not checked: cite the file.
- `examples/playbooks/*.ipynb` carry `metadata.valuein.plan` (`benchmark` | `institutional`) and `executed_at`. `execute-notebooks.yml` (push to `main` on those paths, `workflow_dispatch`, never `pull_request`) re-executes them with the repo secret `VALUEIN_API_KEY` and the bot commits the outputs to `main`; an empty secret fails the job. `scripts/check_notebook_scope.py` (`tests/test_check_notebook_scope.py`) gates them before and after: a `benchmark` notebook uses no Institutional/Pro-only table, method or tool (`RESTRICTED_TABLES`, from `docs/schema.json`) and only S&P 500 tickers/CIKs (sample `index_membership`), and no output holds a path or key.
- `server.json` and every `GEN:` block are bot-written: `sync-mcp-manifest.yml` (cron 03:00 UTC, `repository_dispatch` `mcp-manifest-updated` from the MCP prod deploy, a push to `main` touching the generator or a file it writes, `workflow_dispatch`; runs queue, and a push rejected because `main` moved resets and renders again, never rebases; `tests/test_workflow_wiring.py`) rewrites `version`, `tools_summary`, the README block, the `docs/MCP_TOOLS.md` blocks (agent contract verbatim from `agent_contract.markdown`; per-tool `inputs`, `output_fields`, `paging`) and the AGENTS.md agent-contract block from `https://mcp.valuein.biz/manifest.json`. A manifest without those fields exits 4 and writes nothing. Hand prose outside the markers is free; a schema claim (an input, a return shape, an error code, paging) belongs in the generated blocks only. ⚠️ Never hand-edit them: a registry version is immutable (a second publish is rejected), and a hand bump falsely claims what is deployed. ⚠️ `sync_mcp_manifest.py` reads the live manifest unless `MCP_MANIFEST_PATH` names a file (`load_manifest`; no sibling-checkout fallback, so a stale local mcp tree can't leak in): never commit a `server.json` rendered from anything but the deployed version.
- ⚠️ A `GITHUB_TOKEN` push never fires `publish-mcp.yml`'s `push` trigger, so the sync calls it via `workflow_call` with the pushed SHA, only when `check_registry_sync.py` reports the registry stale. Never gate publishing on a repo diff: after one failed publish nothing diffs and publishing is skipped forever. Drift is registry vs live Worker, never file vs Worker.
- Publish guard (`doc-integrity.yml` runs `pytest tests`; `tests/test_sync_mcp_manifest.py`, `tests/test_mcp_docs_render.py`): `HIDDEN_TOOLS` in `scripts/sync_mcp_manifest.py`: a manifest listing one (any status), unjudgeable counts, a `server.json` naming one, or a rendered `GEN:` block / `docs/MCP_TOOLS.md` naming one exits 3 and writes nothing. Remove a name only when that tool ships.
- IP redaction in the generated docs (`IP_DENYLIST_ALTERNATION`, `redact` in `scripts/sync_mcp_manifest.py`): an identifier carrying a denylisted name in a tool/prompt/resource description, enum value, default or output field renders as `[withheld]`; a denylisted tool or input name, or one inside `agent_contract.markdown` (embedded verbatim, never redacted), exits 3. Never widen the gate to make a render pass.

## Accuracy and data claims

- Accuracy figures come only from `docs/accuracy/baseline.json`, quoted with its qualifiers: S&P 500 universe, evaluable filings only, "clean" = passes every active error-severity identity (`standardized_facts._definition`). `data-pipeline:.github/workflows/publish-accuracy-baseline.yml` rewrites it after each successful pipeline run (weekly, not nightly); a missed publish is silent: check `measured_at`.
- `docs/accuracy/identities.json` is generated by `scripts/generate_identities.py` from `postgres:scripts/QA/identities.sql` (active identities); regenerate it when that file changes, never hand-edit. Its error rules equal `baseline.json` `identity_set` (`tests/test_generate_identities.py`).
- ⚠️ The "95% coverage target" strings in `scripts/generate_catalog.py` (`_write_markdown`, `_write_json`) contradict the measured figures: never repeat them.
- `scripts/generate_catalog.py` takes concept names from the live manifest (`DEFAULT_MANIFEST_URL`, override `VALUEIN_MANIFEST_URL`); only ratios are inline (`RATIOS`).
- No CUSIP/CINS/ISIN anywhere: FIGI and LEI (`docs/METHODOLOGY.md`, `sdk:tests/test_identifier_policy.py`). `concept_mapping` is internal: never document it.
- Restatement `disclosure_class` is `non_reliance` | `amended` | `undisclosed`; never call the third "silent" or "hidden" (`docs/schema.json`, `frontend:src/lib/workspace/radar.test.ts`).

## Data primer — what examples and docs assume

Columns: `docs/schema.json` (public subset); query patterns: `docs/QUERY_COOKBOOK.md`.

- Tables: `docs/schema.json` carries the public subset of the exported Parquet tables (schema version in the file). `filing_registrant` (every registrant of an `accession_id`, joins to `filing`) is served on every tier, sample included; `insider_footnote`, `insider_ownership_purpose` and `institutional_other_manager` are Institutional-only, monolithic (no per-CIK partitions). URL shapes: `/v1/sample/{table}` (no `.parquet`, no token), `/v1/{sp500|pro|full}/{table}` with a Bearer token (no token: 302 to sample), per-CIK `/{table}/{cik}.parquet`. Env: the SDK reads `VALUEIN_API_KEY`; `curl`/DuckDB snippets keep the token in `$VALUEIN_TOKEN`.
- Start cross-company queries from `references` (one row per security: `cik`, `symbol`, `name`, `sector`, `status`, `is_active`), never the 3-table join.
- ⚠️ `references.sector` / `industry` / `sic_code` are CURRENT values, not point-in-time: for as-of industry use `industry_classification` (`valid_from <= t AND (valid_to IS NULL OR t < valid_to)`, `valid_to` exclusive, NULL = current; SIC only, no GICS; no rows before a company's first evidence).
- ⚠️ No `is_sp500` flag: membership is `JOIN index_membership ON cik`, half-open (`effective_date <= D < removal_date`; NULL `removal_date` = current).
- ⚠️ PIT: filter `filing_date <= trade_date` (`accepted_at` for intraday), never `report_date`/`period_end`. `ratio.accepted_at` is the vintage (append-on-restatement): filter `<= as_of`, then keep the latest vintage.
- ⚠️ `ratio` holds FY and TTM rows: filter `is_ttm`/`fiscal_period` or screens double-count (`scripts/generate_catalog.py` `_RATIO_FY_TTM_NOTE`).
- ⚠️ `fact.restated` is computed on the warehouse's current state, not PIT: informational only (`docs/schema.json`).
- Survivorship-free: keep non-`ACTIVE` `entity.status` rows and securities with `valid_to IS NOT NULL`; do not restrict history to `is_active`.
- Valuein serves SEC EDGAR data only: no stock-price tables, price methods or price tools. Never add an example, notebook or doc that reads, describes or implies one.
- Use canonical `fact.standard_concept` names (`TotalRevenue`, `NetIncome`, `OperatingCashFlow`, `CAPEX`, `ParentEquity`; list in `docs/data_catalog.md`), not raw tags (`fact.concept`). `COALESCE(derived_quarterly_value, numeric_value)` for cash flow, `ABS(capex)`, `NULLIF(denominator, 0)`.
- ⚠️ The `valuation` table is gone (schema 3.0.0, `data-pipeline:parquet_schema.py`): write no example against it; DCFs come from `client.dcf()` (local, every input traced; notebook 10) or MCP `compute_dcf`. The SDK has no `generate_*` document proxies: files come from the Workspace or the MCP tools.

## Examples and notebooks

- Scripts: one concept per file, snake_case names (no numeric prefix), under 150 lines, `from valuein_sdk import ValueinClient`, `with ValueinClient() as client:`, module docstring, no keys, bucket names or internal URLs (`CONTRIBUTING.md`). The client is lazy (a table downloads on first use); `tables=[...]` forces an eager load, so do not add it for speed.
- Notebooks: `NN_snake_case.ipynb` (the numeric prefix is the learning-path order indexed in `examples/README.md`), committed with outputs executed on the sample tier.
- Standalone on the sample tier, or the docstring states the minimum tier (`smart_money_screen.py` needs `full`). ⚠️ `ValueinClient()` silently picks up `VALUEIN_API_KEY` or a `.env` found upward from the cwd: pass `api_key=""` to force the sample tier (`sdk:valuein_sdk/client.py`).
- `client.run_query(sql)`, `client.run_template(name, **kwargs)`: kwargs only, bare ticker; there is no `client.query()`; pinned by `sdk:tests/test_run_template.py` `TestCallingConvention`.
- A script and its paired notebook (pairs listed in `examples/README.md`, e.g. `01_quickstart.ipynb` = `getting_started.py`) change together in one PR.
- Only `pit_factor_dataset.py` runs in automation (`sdk:.github/workflows/example-live-smoke.yml`, non-blocking): run any other example you touch.

## AGENTS.md

External-agent-facing product document, not Claude instructions: `cloudflare:workers/agent-pay/src/routes/discovery.ts` (`AGENTS_MD_URL`) links agents to its GitHub URL, so keep its path, purpose and audience. Sources: tiers and subscription prices `cloudflare:shared/plans.ts` (`PLANS`); MPP prices, categories and the token discount `cloudflare:shared/mpp-pricing.ts` (the one price book; check a live quote at `https://api.valuein.biz/api/mpp/quote`); payment behaviour `cloudflare:workers/agent-pay/src/routes/mpp-{call,receipt}.ts`; MCP tools `mcp:manifest.json`; SDK calls `sdk:valuein_sdk/client.py`. No hardcoded counts or versions, no internal repos. Never promise "not charged" beyond `mpp-call` (`PAYMENT_STATE_UNKNOWN`, receipt `unconfirmed`). It moves with `CONTRIBUTING.md`.

## Third-party index trademarks

Founder 2026-11-02: membership dates are facts, and naming an index in plain words is nominative fair use.

- Data values and API keys keep the index names (`index_name='SP500'`, tier key `sp500`, `/v1/sp500/`, env vars, SDK `index="SP500"`); they identify facts, never rename them.
- Allowed: plain-text descriptive mentions anywhere (README, docs, examples), e.g. "every S&P 500 member since 1996, including former members, so backtests are survivorship-bias-free". Prefer that over euphemisms such as "large-cap US benchmark universe".
- Never: an index name as a plan, tier, product or directory-listing NAME (the free tier is "Benchmark"; `server.json` and registry titles carry no index name). No logos, no implied endorsement or licence, never claim data from an index provider.
- The notice appears ONCE per page that names an index (README "Trademarks", verbatim; other pages the short form: "Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider."), never repeated within a page. `tests/test_trademark_notice.py` pins it.
- Sources: index membership is built from SEC filings only (founder, 2026-12-03): name them concretely (index funds' N-PORT, N-CSR, N-30D and N-Q schedules; issuers' own filings such as 8-Ks, 10-Ks, 10-Qs, Form 25 / 15 and 8-K12B / 8-K12G3); never name a list website or a fund firm, never say we check against a provider's own lists or announcements, never scrape provider sites.

## Docs & git

- Update `README.md` only for upstream changes; its MCP counts are bot-written.
- Conventional commits; a PR says what was wrong, what is right now, and the source of truth.
