# Valuein MCP — Tool Reference

Valuein's MCP server exposes SEC EDGAR fundamentals to any MCP-capable AI client (Claude, Copilot, ChatGPT, Cursor, custom agents). It speaks the stateless **Streamable HTTP** transport and serves clients of MCP spec **2025-11-25** and **2026-07-28**.

- **Endpoints:** three public ones, each a different surface:
  - `https://mcp.valuein.biz/mcp`: the full catalog; your plan decides the data. The only endpoint that offers agent payments (MPP).
  - `https://mcp.valuein.biz/research/mcp`: read-only research tools, no sign-in needed (sign-in optional), no payments. The surface listed in AI app directories.
  - `https://mcp.valuein.biz/workspace/mcp`: the data tools plus your Workspace (watchlists, signals, reports, agents); sign-in required.
- **Auth:** `Authorization: Bearer <your_api_token>` (same token as the SDK and bulk-data API), or sign in with OAuth: connect with no header and the client discovers the server's OAuth metadata and sends you to the valuein.biz login; the token it gets works only on the endpoint you connected. With no token at all, `/mcp` serves the free sample and `/research/mcp` its read-only tools.
- **Registry:** `biz.valuein/mcp` on [registry.modelcontextprotocol.io](https://registry.modelcontextprotocol.io)
- **Manifest in this repo:** [`server.json`](../server.json)
- **Live manifest:** `https://mcp.valuein.biz/manifest.json` — the source every table on this page is generated from. The tables below describe `/mcp`, the full catalog.

The server registers tools across data lookup, screening, point-in-time financials, smart money, persisted research state (watchlists, citation overrides, signals, reports, scheduled tasks, rules, staged-action approvals, the morning brief and agent runs), report publishing, compute (DCF, three-statement, LBO, accretion/dilution, forensic audit, bounded point-in-time backtest) and document generation, plus analyst SOP prompts and reference resources. Live counts: `curl -s https://mcp.valuein.biz/manifest.json | jq .counts` (mirrored, by a daily sync, in [`server.json`](../server.json)).

Tier gating happens at the data layer — Sample / Benchmark tokens see the Sample / Benchmark slices (S&P 500 members since 1996, former members included); Pro sees the full active + delisted US universe with a rolling point-in-time window (10-K / 10-Q / 8-K / 20-F / 40-F; live window and universe size: `https://data.valuein.biz/v1/plans`); Institutional adds amendments (10-K/A, 10-Q/A) and the smart-money dataset (insider transactions on Forms 3 / 4 / 5 / 144 + institutional ownership on Forms 13F / 13D / 13G), unlimited fundamentals history back to 1993, and filing-event webhooks, for single-seat internal use only (no redistribution); Enterprise (a firm licence by Enterprise Agreement, with analyst seats included and unlimited agents for internal use) adds firm-wide use and, where the Order Form says so, display in your own products and client deliverables with attribution; service levels live in the Order Form. Redistribution, resale and white-label need a separate Redistribution Licence, which no plan includes.

Everything between `GEN` markers on this page is written by `scripts/sync_mcp_manifest.py` from the live manifest and checked on every push and pull request (`--check` fails on any difference); never edit it by hand.

---

## How to connect

### Claude

Customize → Connectors → **+ Add** → **Add custom connector**, paste `https://mcp.valuein.biz/mcp`, and sign in with your Valuein account. To use a token in Claude Desktop instead: its `claude_desktop_config.json` starts local servers only, so the `mcp-remote` bridge (needs Node.js) connects it to the hosted endpoint:

```json
{
  "mcpServers": {
    "valuein": {
      "command": "npx",
      "args": ["-y", "mcp-remote", "https://mcp.valuein.biz/mcp", "--header", "Authorization:${AUTH_HEADER}"],
      "env": { "AUTH_HEADER": "Bearer YOUR_VALUEIN_API_KEY" }
    }
  }
}
```

### Cursor / VS Code / Windsurf / LangChain / LlamaIndex / any Streamable-HTTP MCP client

Same URL + Bearer token. One-click install links and a config snippet for each are in the [README](../README.md#install-in-your-client). The server advertises tool, prompt, and resource listings on the standard MCP discovery endpoints — no extra configuration needed.

### Sample token

The Sample tier works without a token but only against the sample slice. To explore the full universe and history, [register](https://valuein.biz/signup/free) (Free, S&P 500 members since 1996, former members included, only) or [subscribe](https://valuein.biz/pricing) (Pro / Institutional).

---

<!-- GEN:agent-contract -->
## Reading tool results: errors and paging

Agent contract v1, generated from the server's code. Live copy: `curl -s https://mcp.valuein.biz/manifest.json | jq .agent_contract`.

### Errors

A tool error is a result with `isError: true`. It carries **no `structuredContent`**: the error is one JSON object in the first text block.

```js
const { error } = JSON.parse(result.content[0].text);
if (error.code === "TICKER_NOT_FOUND") { /* resolve the company with search_companies */ }
```

| Field | Always present | Meaning |
|---|---|---|
| `code` | yes | Stable machine code; branch on this, never on the prose. |
| `title` | yes | Short human title for the code. |
| `detail` | yes | The sentence a person should read: what happened and what to do next. |
| `status` | yes | HTTP-style status. 429 and 503 are transient: retry after a pause. Any other 4xx fails the same way until the call changes (its arguments, the plan, or a payment). |
| `type` | yes | Documentation URI for the code. |
| `extensions` | yes | Code-specific fields, e.g. `required_plan`, `upgrade_url`, `remediation.options`, `retryable`. |
| `request_id` | no | Present when the request had an id; quote it to support. `instance` carries the same value. |
| `tool` | no | The tool that answered, when known. |

When the first text block is not JSON, the protocol layer answered instead of the tool; read it as plain text. `Input validation error` means the arguments do not match the tool's input schema: fix the call, since a retry fails the same way. `Tool … not found` means the tool name is wrong. `Output validation error` is a server fault: report it with `submit_feedback`.

| Code | Status | Title |
|---|---|---|
| `TICKER_NOT_FOUND` | 404 | Ticker not found |
| `TICKER_DELISTED` | 410 | Ticker delisted |
| `ENTITLEMENT_DENIED` | 403 | Data not available on current plan |
| `DATA_NOT_AVAILABLE_FOR_PERIOD` | 404 | No data for requested period |
| `NO_FACTS_BEFORE_AS_OF_DATE` | 404 | Temporal filter excluded all data |
| `FEATURE_NOT_AVAILABLE` | 501 | Feature not yet available |
| `INVALID_ARGUMENT` | 400 | Invalid argument |
| `RATE_LIMITED` | 429 | Rate limit exceeded |
| `QUOTA_EXCEEDED` | 402 | Plan quota exceeded |
| `LIMIT_EXCEEDED` | 402 | Plan limit reached |
| `UPSTREAM_UNAVAILABLE` | 503 | Upstream data store unavailable |
| `STALE_SNAPSHOT` | 503 | Snapshot rotating; retry |
| `FILE_TOO_LARGE` | 413 | Partition exceeds Worker memory limit |
| `NOT_FOUND` | 404 | Resource not found |
| `FIGURES_UNVERIFIED` | 409 | Report contains contradicted figures |
| `PRICE_UNDATED` | 409 | Report holds an undated share price |
| `PRICE_SERIES_NOT_ALLOWED` | 409 | Report holds a price series |
| `VERIFICATION_UNAVAILABLE` | 503 | Verification service unavailable |
| `APPROVAL_REQUIRED` | 409 | Waiting for a person's approval |
| `AMBIGUOUS_COMPANY` | 409 | More than one company matches |
| `METHOD_NOT_APPLICABLE` | 422 | Method does not apply to this company |
| `INTERNAL_ERROR` | 500 | Internal server error |

### Paging

**Offset paging** (`get_pit_universe`, `screen_universe`): `limit` is the page size and `offset` is where the page starts. While rows remain, the result carries `truncation` with `next_offset`: call again with the same arguments and `offset` set to `truncation.next_offset`, until a result has no `truncation`.

**Cursor paging** (`list_citation_overrides`, `list_my_reports`, `list_pending_approvals`, `list_report_versions`, `list_restatements`, `list_rules`, `list_scheduled_tasks`, `list_signal_inbox`, `list_signals`, `list_watchlists`, `search_reports`): Pass the `next_cursor` of one result as `cursor` on the next call, with the same other arguments. A null `next_cursor` is the last page.

### The `_meta` envelope

Every success result carries `structuredContent._meta`. Each tool's outputSchema declares it once as an open object; its fields are documented here, not per tool. Read `source`, `pit_safe` and `as_of_date` for provenance and `fundamentals_as_of` (not `last_updated`) for how current the statements are. A field may be absent on a surface that does not serve it.

| Field | Always present | Meaning |
|---|---|---|
| `data_plan` | yes | Plan key the call ran on: sample (no sign-in), sp500 (Benchmark), pro (Pro), full (Institutional). |
| `schema_version` | yes | Parquet schema version from manifest.json |
| `snapshot` | yes | Snapshot directory name (e.g. snapshot_20260420) |
| `last_updated` | yes | ISO timestamp when the snapshot was exported |
| `fundamentals_as_of` | no | ISO timestamp when the FINANCIAL STATEMENTS were last rebuilt in bulk. Use THIS — not `last_updated` — when telling a user how current the cross-sectional fundamentals are. The snapshot can be republished while the statements are carried forward unchanged, so `last_updated` can be more recent than the numbers it sits next to. It is a floor for a single filer, not a ceiling: a filer with a live partition receives its filing, facts and ratios intraday (minutes after EDGAR dissemination), so an entity-scoped read may carry a filing newer than this; cross-sectional ranks (factor scores, earnings signals) refresh with the weekly bulk export. |
| `source` | yes | Always "SEC EDGAR" for a tool that reads filings. |
| `ticker` | no | The company the call was about, when it named one. |
| `as_of_date` | no | The point-in-time cutoff applied, or null when none was asked for. |
| `pit_safe` | yes | true iff a zero-look-ahead point-in-time cut was applied to every returned figure |
| `result_count` | no | Rows in this result. |
| `request_id` | no | Per-request correlation id (8-char) |
| `latency_ms` | no | Wall-clock milliseconds this tool call took, measured server-side around the handler. |
| `cost_usd` | no | Per-call cost transparency. Omitted for subscription-only and free tools, which have no MPP price. |
| `rate_limit` | no | Caller's remaining budget |
| `mpp_override` | no | Set when this single response was paid for over MPP: the payment's order was honoured for this call only, and the payment is captured only when this is present. |
| `mpp_verification` | no | Verification tools only, when some figures are outside the caller's plan. Figures the plan covers are always verified free; a Valuein account also verifies its first figures free, once, figures outside its plan included (the verification trial, size in pricing://current). served_free = own-plan figures plus trial figures; trial_used / trial_remaining = this run's draw and what the account has left; needs_payment = figures still to pay for (the paid verification run). A guest has no trial: note says how to get it. |
| `mpp_offer` | no | Present when figures still need payment: the MPP option (price, resource_url, request body) for the full run. |
| `data_quality` | no | Server-side invariants run on this response |
| `truncation` | no | Set when fewer rows were returned than requested — explains why and points to a remedy |
| `limit_warnings` | no | Soft-warning array for partial fulfillment. Each entry carries a stable subcode + remediation.options[]. AI agents pattern-match on subcode. |
<!-- /GEN:agent-contract -->

---

## Tools

<!-- GEN:mcp-tool-reference -->
_Generated from the MCP server manifest (v3.71.0) by `scripts/sync_mcp_manifest.py`. Do not edit by hand: the next sync overwrites it._

**116 tools**, in the server's registration order. Effect comes from each tool's MCP annotations (`readOnlyHint`, `destructiveHint`); paging is explained in the agent contract above. Descriptions are the manifest's summaries: the live `tools/list` response carries each tool's full description and JSON Schema.

Plan keys: `sample` = Sample · `sp500` = Benchmark (free) · `pro` = Pro · `full` = Institutional.

Identifiers shown as `[withheld]` name internal datasets and are left out of this public page; the live `tools/list` response carries them.

| Tool | Title | Min plan | Effect | Paging |
|---|---|---|---|---|
| [`search_companies`](#search_companies) | Search Companies | `sample` | read-only | none |
| [`get_company_fundamentals`](#get_company_fundamentals) | Company Fundamentals | `sample` | read-only | none |
| [`get_valuation_metrics`](#get_valuation_metrics) | Valuation Metrics | `sample` | read-only | none |
| [`get_financial_ratios`](#get_financial_ratios) | Financial Ratios | `sample` | read-only | none |
| [`get_segment_figures`](#get_segment_figures) | Segment, Region, Product and Customer Figures | `sample` | read-only | none |
| [`get_sec_filing_links`](#get_sec_filing_links) | SEC Filing Links | `sample` | read-only | none |
| [`list_filing_forms`](#list_filing_forms) | Filed Form Types | `sample` | read-only | none |
| [`latest_filings`](#latest_filings) | Latest Filings | `sample` | read-only | none |
| [`list_filing_sections`](#list_filing_sections) | List Filing Sections | `sample` | read-only | none |
| [`read_filing_section`](#read_filing_section) | Read Filing Section | `sample` | read-only | none |
| [`find_in_filing`](#find_in_filing) | Find in Filing | `sample` | read-only | none |
| [`search_filing_notes`](#search_filing_notes) | Search Filing Notes | `sample` | read-only | none |
| [`find_companies_saying`](#find_companies_saying) | Find Companies Saying | `sample` | read-only | none |
| [`get_capital_allocation_profile`](#get_capital_allocation_profile) | Capital Allocation Profile | `sample` | read-only | none |
| [`get_peer_comparables`](#get_peer_comparables) | Peer Comparables | `sample` | read-only | none |
| [`get_pit_universe`](#get_pit_universe) | Point-in-Time Universe | `sample` | read-only | offset |
| [`get_compute_ready_stream`](#get_compute_ready_stream) | Compute-Ready Stream | `sample` | read-only | none |
| [`describe_schema`](#describe_schema) | Describe Data Schema | `sample` | read-only | none |
| [`list_sops`](#list_sops) | List Research Playbooks (SOPs) | `sample` | read-only | none |
| [`get_sop`](#get_sop) | Get Research Playbook (SOP) | `sample` | read-only | none |
| [`verify_fact_lineage`](#verify_fact_lineage) | Verify Fact Lineage | `sample` | read-only | none |
| [`verify_facts`](#verify_facts) | Verify Facts (batch) | `sample` | read-only | none |
| [`match_derived`](#match_derived) | Match Derived Figures | `sample` | read-only | none |
| [`match_reported`](#match_reported) | Match Printed Numbers To Filing Facts | `sample` | read-only | none |
| [`verify_filing_figures`](#verify_filing_figures) | Verify Filing Figures | `sample` | read-only | none |
| [`compare_periods`](#compare_periods) | Compare Financial Periods | `sample` | read-only | none |
| [`screen_universe`](#screen_universe) | Screen Universe by Factor Scores | `sample` | read-only | offset |
| [`get_earnings_signals`](#get_earnings_signals) | Earnings Signals | `sample` | read-only | none |
| [`get_filing_review_pack`](#get_filing_review_pack) | Filing Review Pack | `sample` | read-only | none |
| [`get_company_brief_pack`](#get_company_brief_pack) | Company Brief Pack | `sample` | read-only | none |
| [`list_restatements`](#list_restatements) | Restatement Radar Feed | `sample` | read-only | cursor |
| [`explain_restatement`](#explain_restatement) | Explain a Restatement | `sample` | read-only | none |
| [`submit_feedback`](#submit_feedback) | Submit Feedback | `sample` | writes | none |
| [`submit_artifact_feedback`](#submit_artifact_feedback) | Submit Artifact Feedback | `sample` | writes | none |
| [`get_insider_transactions`](#get_insider_transactions) | Insider Transactions | `full` | read-only | none |
| [`get_institutional_holdings`](#get_institutional_holdings) | Institutional Holdings (by issuer) | `full` | read-only | none |
| [`get_manager_portfolio`](#get_manager_portfolio) | Manager Portfolio (13F by filer) | `full` | read-only | none |
| [`get_blockholders`](#get_blockholders) | Blockholders (SC 13D / 13G) | `full` | read-only | none |
| [`get_insider_sentiment`](#get_insider_sentiment) | Insider Sentiment (composite) | `full` | read-only | none |
| [`get_top_holders`](#get_top_holders) | Top Holders (composite, classified) | `full` | read-only | none |
| [`get_smart_money_flow`](#get_smart_money_flow) | Smart Money Flow (composite) | `full` | read-only | none |
| [`get_ownership_pack`](#get_ownership_pack) | Ownership Pack | `full` | read-only | none |
| [`restore_deleted`](#restore_deleted) | Restore a Deleted Item | `sp500` | writes | none |
| [`undo_change`](#undo_change) | Undo a Change | `sp500` | writes | none |
| [`run_workflow`](#run_workflow) | Run Saved Workflow | `sp500` | read-only | none |
| [`list_citation_overrides`](#list_citation_overrides) | List Citation Overrides | `sp500` | read-only | cursor |
| [`list_figure_reviews`](#list_figure_reviews) | List Figure Reviews | `sp500` | read-only | none |
| [`get_research_file`](#get_research_file) | Get Auditable Research File | `sp500` | read-only | none |
| [`verify_report_figures`](#verify_report_figures) | Verify Report Figures | `sp500` | read-only | none |
| [`save_watchlist`](#save_watchlist) | Save Watchlist | `sp500` | writes | none |
| [`list_watchlists`](#list_watchlists) | List Watchlists | `sp500` | read-only | cursor |
| [`get_watchlist`](#get_watchlist) | Get Watchlist | `sp500` | read-only | none |
| [`delete_watchlist`](#delete_watchlist) | Archive Watchlist | `sp500` | destructive | none |
| [`set_agent_memory`](#set_agent_memory) | Set Agent Memory | `sp500` | writes | none |
| [`get_agent_memory`](#get_agent_memory) | Get Agent Memory | `sp500` | read-only | none |
| [`delete_agent_memory`](#delete_agent_memory) | Delete Agent Memory | `sp500` | destructive | none |
| [`watchlist_diff`](#watchlist_diff) | Watchlist Diff | `sp500` | read-only | none |
| [`create_signal`](#create_signal) | Create Signal | `sp500` | writes | none |
| [`update_signal`](#update_signal) | Update Signal | `sp500` | writes | none |
| [`list_signals`](#list_signals) | List Signals | `sp500` | read-only | cursor |
| [`delete_signal`](#delete_signal) | Delete Signal | `sp500` | destructive | none |
| [`test_signal`](#test_signal) | Test Signal (synthetic fire) | `sp500` | writes | none |
| [`list_signal_inbox`](#list_signal_inbox) | List Signal Inbox | `sp500` | read-only | cursor |
| [`mark_inbox_read`](#mark_inbox_read) | Mark Inbox Item Read | `sp500` | writes | none |
| [`dismiss_inbox_item`](#dismiss_inbox_item) | Dismiss Inbox Item | `sp500` | destructive | none |
| [`stage_action`](#stage_action) | Stage Action | `sp500` | writes | none |
| [`list_pending_approvals`](#list_pending_approvals) | List Pending Approvals | `sp500` | read-only | cursor |
| [`schedule_task`](#schedule_task) | Schedule Task | `sp500` | writes | none |
| [`list_scheduled_tasks`](#list_scheduled_tasks) | List Scheduled Tasks | `sp500` | read-only | cursor |
| [`cancel_scheduled_task`](#cancel_scheduled_task) | Cancel Scheduled Task | `sp500` | destructive | none |
| [`create_rule`](#create_rule) | Create Rule | `sp500` | writes | none |
| [`list_rules`](#list_rules) | List Rules | `sp500` | read-only | cursor |
| [`delete_rule`](#delete_rule) | Delete Rule | `sp500` | destructive | none |
| [`test_rule`](#test_rule) | Test Rule (dry run) | `sp500` | read-only | none |
| [`get_morning_brief`](#get_morning_brief) | Get Morning Brief | `sp500` | read-only | none |
| [`list_agent_runs`](#list_agent_runs) | List Agent Runs | `sp500` | read-only | none |
| [`get_agent_run`](#get_agent_run) | Get Agent Run | `sp500` | read-only | none |
| [`save_agent`](#save_agent) | Save Agent | `sp500` | writes | none |
| [`list_agents`](#list_agents) | List Agents | `sp500` | read-only | none |
| [`get_agent`](#get_agent) | Get Agent | `sp500` | read-only | none |
| [`delete_agent`](#delete_agent) | Delete Agent | `sp500` | destructive | none |
| [`run_agent`](#run_agent) | Run Agent | `sp500` | writes | none |
| [`create_report`](#create_report) | Create Research Report | `sp500` | writes | none |
| [`get_report`](#get_report) | Get Research Report | `sp500` | read-only | none |
| [`check_report_figures_current`](#check_report_figures_current) | Check Report Figures Are Current | `sp500` | read-only | none |
| [`list_my_reports`](#list_my_reports) | List My Research Reports | `sp500` | read-only | cursor |
| [`delete_report`](#delete_report) | Delete (Soft) Research Report | `sp500` | destructive | none |
| [`publish_report`](#publish_report) | Publish Report (free) | `sp500` | writes | none |
| [`unpublish_report`](#unpublish_report) | Unpublish Report (back to private) | `sp500` | destructive | none |
| [`search_reports`](#search_reports) | Search Published Reports | `sample` | read-only | cursor |
| [`compute_dcf`](#compute_dcf) | Compute Forward DCF | `sp500` | read-only | none |
| [`forensic_audit`](#forensic_audit) | Forensic Audit (Beneish + Sloan + Solvency) | `sp500` | read-only | none |
| [`get_pit_valuation_ratios`](#get_pit_valuation_ratios) | Point-in-Time TTM Financials | `pro` | read-only | none |
| [`get_price_history`](#get_price_history) | Daily Price History | `sp500` | read-only | none |
| [`find_companies_that_fit`](#find_companies_that_fit) | Find Companies That Fit | `sp500` | read-only | none |
| [`get_portfolio_risk`](#get_portfolio_risk) | Get Portfolio Risk | `sp500` | read-only | none |
| [`run_backtest`](#run_backtest) | Run Bounded Factor Backtest | `pro` | read-only | none |
| [`project_three_statement`](#project_three_statement) | Project Linked Three-Statement Model | `sp500` | read-only | none |
| [`compute_lbo`](#compute_lbo) | Compute LBO Returns (IRR + MOIC) | `sp500` | read-only | none |
| [`compute_accretion_dilution`](#compute_accretion_dilution) | Compute M&A Accretion/Dilution | `sp500` | read-only | none |
| [`audit_lookahead`](#audit_lookahead) | Look-Ahead Audit | `sp500` | read-only | none |
| [`compute_price_multiples`](#compute_price_multiples) | Compute Multiples on Your Price | `sample` | read-only | none |
| [`update_report`](#update_report) | Update Report Sections | `sp500` | writes | none |
| [`edit_report`](#edit_report) | Edit Report Draft (Anchored) | `sp500` | writes | none |
| [`list_report_versions`](#list_report_versions) | List Report Versions | `sample` | read-only | cursor |
| [`get_report_version`](#get_report_version) | Get Report Version | `sample` | read-only | none |
| [`render_report`](#render_report) | Render Report Download URL | `sample` | writes | none |
| [`save_freeform_report`](#save_freeform_report) | Save Markdown as a Draft Report | `sp500` | writes | none |
| [`get_uploaded_document`](#get_uploaded_document) | Read an Uploaded Document | `sp500` | read-only | none |
| [`list_uploaded_documents`](#list_uploaded_documents) | List Uploaded Documents | `sp500` | read-only | none |
| [`delete_uploaded_document`](#delete_uploaded_document) | Delete an Uploaded Document | `sp500` | destructive | none |
| [`generate_dcf_xlsx`](#generate_dcf_xlsx) | Generate DCF Workbook (xlsx) | `pro` | writes | none |
| [`generate_research_brief_docx`](#generate_research_brief_docx) | Generate Research Brief (docx) | `pro` | writes | none |
| [`generate_comps_xlsx`](#generate_comps_xlsx) | Generate Peer Comparables Workbook (xlsx) | `pro` | writes | none |
| [`generate_lbo_xlsx`](#generate_lbo_xlsx) | Generate LBO Workbook (xlsx) | `pro` | writes | none |
| [`generate_three_statement_xlsx`](#generate_three_statement_xlsx) | Generate Three-Statement Workbook (xlsx) | `pro` | read-only | none |

### `search_companies`

**Search Companies** · min plan `sample` · read-only · paging: none

Find a US public company by name, ticker, CIK or SIC code and get its stable `cik`. Call it once, then pass `cik` to every other tool: a ticker can be recycled to another company (DEC, AMR). `resolution` says what happened: `resolved`, `ticker_reused`, `inactive` (no longer fi...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `query` | string | no | — | Free-text search over company name and ticker. Case-insensitive. E.g. 'Apple', 'AAPL', 'Microsoft', 'semiconductor'. |
| `cik` | string | no | — | SEC CIK identifier (exact match). E.g. '0000320193' for Apple. |
| `sic_code` | string | no | — | 4-digit SIC industry code. E.g. '7372' for Prepackaged Software. |
| `is_active` | boolean | no | — | Filter on whether the LISTING is current. true = currently trading; false = superseded listings only (delisted, or a ticker that moved to a new registrant). Omit to return both. |
| `is_sp500` | boolean | no | — | Filter to current S&P 500 members only. |
| `include_inactive` | boolean | no | default `true` | Whether delisted / superseded listings may appear in results. Defaults to true — this is a survivorship-free product, so a search must not silently hide dead companies by default. Set to false to restrict to currently-active listings only (equivalent to `is_active: true`, but as a search-scope toggle rather than a hard filter). If `is_active` is also supplied, `is_active` wins. |
| `limit` | integer | no | default `25` | Maximum number of results to return (1–50). Defaults to 25. |
| `as_of_date` | string | no | — | Point-in-time day for `resolution`: a reused ticker resolves to the company that held it that day, and former names in use that day are preferred. Does not filter `companies`. |

**Output fields:** `query`, `results_returned`, `companies`, `resolution`

### `get_company_fundamentals`

**Company Fundamentals** · min plan `sample` · read-only · paging: none

As-reported statement figures for one company by fiscal period, from 10-K and 10-Q filings: revenue, gross profit, operating income, net income, diluted EPS, assets, liabilities, equity, cash, debt, operating cash flow and capex, each with `fact_id`. For one figure with its fi...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT, BRK.B — or a CIK (SEC identifier), e.g. '0000320193'. |
| `fiscal_year` | integer | no | — | Fiscal year (YYYY). Omit to return the most recent available years. |
| `period` | enum | no | one of `annual`, `quarterly`, `ttm`; default `annual` | Filing period granularity. Annual uses 10-K; quarterly uses 10-Q. `ttm` is the twelve months to each period end: the last fiscal year, plus this year to date, less the same months a year before, all as filed (four quarters where one is missing). A figure is null when the company restated the year before (`basis_changed`) or a period is missing; `ttm` in each row says which. EPS is never added up; balances are those of the period end. |
| `as_of_date` | string | no | — | Point-in-time date (YYYY-MM-DD). Only returns facts with accepted_at on or before this date — eliminates look-ahead bias for backtesting. Omit for the full dataset. |
| `limit` | integer | no | default `5` | Maximum number of periods to return (1–40). Defaults to 5. |
| `strict` | boolean | no | default `false` | When true, fail with LIMIT_EXCEEDED (subcode DEPTH_LIMIT_EXCEEDED) if the plan cannot satisfy the requested limit. Default false: return what's available and explain the gap in _meta.truncation. |
| `lineage_detail` | enum | no | one of `off`, `compact`, `full`; default `compact` | Per-period provenance envelope + per-metric availability/provenance sidecars. 'compact' (default) returns source_filing + source_url (the SEC Inline-XBRL viewer with every tagged fact highlighted when the filing is iXBRL, else the rendered document, else the filing index) + sec_url/document_url/inline_viewer_url + restated flag, plus lean per-metric availability + fact_id + source_filing. 'full' adds first_filed_at + accepted_at + per-metric source_url + computed inputs[]. 'off' omits all provenance. |
| `response_format` | enum | no | one of `flat`, `envelope`; default `flat` | Output shape. 'flat' (default) returns the legacy `metrics` object plus the additive `metrics_availability`/`metrics_provenance`/`metrics_display` sidecars — `metrics_display` holds each figure already rendered for prose ("$402.83B"), and you should quote it verbatim rather than reformatting `metrics` yourself. 'envelope' additionally attaches `metric_envelopes` — one canonical {metric,value,unit,scale,period,availability,provenance,display} object per metric. Both shapes carry the same display strings. |
| `min_confidence` | number | no | — | Withhold any metric whose backing fact scores below this confidence [0, 1]. The score falls only for evidence against the number: an accounting identity that fails, a later filing that revised it, an unaudited filing. It is NOT a function of age: a clean 1995 fact scores the same as a clean 2026 one. Guide: 0.95 = 'no evidence against this number' (the normal case, in every year); 0.80 = tolerate a fact a later filing revised; 0.60 = tolerate a filing whose accounting identities failed. A withheld metric is reported as availability:'suppressed' — never dropped silently, and never as 'not_reported', which would claim the company did not file it. Facts with no confidence score are withheld too (fail closed). |
| `note_topics` | array | no | — | Add figures from the notes to each period (`note_figures`), up to 3 topics of: debt_maturities, leases, taxes, intangibles, stock_compensation, inventory, pension, commitments, share_claims. E.g. ["leases"] for lease payments by year, ["debt_maturities"] for when debt comes due. `share_claims` adds each period's options, share units, warrants and convertibles as `share_claims`. |

**Output fields:** `ticker`, `company_name`, `cik`, `period`, `as_of_date`, `years_returned`, `data`

### `get_valuation_metrics`

**Valuation Metrics** · min plan `sample` · read-only · paging: none

Profitability, cash-flow and leverage metrics per period for one company (margins, returns, debt to equity, free cash flow), each with its provenance, plus two assumption-free reference points (`graham_number`, `ncav_per_share`). For the full ratio table use `get_financial_rat...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT — or a CIK (SEC identifier), e.g. '0000320193'. |
| `fiscal_year` | integer | no | — | Fiscal year (YYYY). Omit to return most recent periods. |
| `period` | enum | no | one of `annual`, `quarterly`; default `annual` | Filing period granularity. Annual uses 10-K; quarterly uses 10-Q. |
| `as_of_date` | string | no | — | Point-in-time date (YYYY-MM-DD). Only returns data with accepted_at on or before this date. Eliminates look-ahead bias for backtesting. |
| `limit` | integer | no | default `5` | Maximum number of periods to return (1–40). Defaults to 5. |

**Output fields:** `ticker`, `period`, `as_of_date`, `periods_returned`, `data`

### `get_financial_ratios`

**Financial Ratios** · min plan `sample` · read-only · paging: none

Precomputed ratios for one company by period. A bare call returns the 2 most recent periods without growth and rank; pass `categories` for those and `limit` (up to 20) for more periods. Categories: profitability, liquidity, leverage, efficiency, per-share, owner earnings, pric...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT — or a CIK (SEC identifier), e.g. '0000320193'. |
| `categories` | array | no | — | Ratio categories to include (see the enum). Omit to return every category this ticker has except growth and rank, which are returned only when named here. `valuation` (graham_number, ncav_per_share) are precomputed at each fiscal period end. Availability is per-ticker (the envelope lists this ticker's available_categories). |
| `fiscal_period` | enum | no | one of `FY`, `TTM`, `Q1`, `Q2`, `Q3`, `Q4` | Filter to a specific fiscal period type. Use 'TTM' for trailing twelve months. Omit to return both annual (FY) and TTM rows. |
| `as_of_date` | string | no | — | Historical cutoff (canonical cross-tool date param). PIT by SEC accepted_at when the ratio data carries it (latest value knowable on/before the date, zero look-ahead, _meta.pit_safe=true), else by ratio.period_end (pit_safe=false). For guaranteed accepted_at PIT use get_company_fundamentals. |
| `period_end_before` | string | no | — | Alias of as_of_date (as_of_date preferred — the canonical name). Returns ratios with period_end on or before this date. |
| `limit` | integer | no | default `2` | Number of distinct period_end dates to return (1–20). Defaults to 2. Within each period, all matching ratio_names are included. |

**Output fields:** `ticker`, `plan`, `note`, `periods_returned`, `data`, `lineage`

### `get_segment_figures`

**Segment, Region, Product and Customer Figures** · min plan `sample` · read-only · paging: none

Figures by segment, region, product or large customer, as filed, with `sg1:` ids. State a share of total only when `share_of_total_allowed`. Names are filing text. Plan: every plan.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | no | — | Ticker or CIK. Give this or `cik`. |
| `cik` | string | no | — | The company's CIK. |
| `split` | enum | yes | one of `segment`, `region`, `product`, `customer` | Which split: segment, region, product or customer. |
| `concept` | string | no | — | One figure, e.g. TotalRevenue, OperatingIncome, TotalAssets, CAPEX, or an XBRL tag. Default: all. |
| `fiscal_year` | integer | no | — | One fiscal year. |
| `period` | enum | no | one of `FY`, `Q1`, `Q2`, `Q3`, `Q4` | Fiscal period. Default: all. |
| `as_of_date` | string | no | — | Point in time: only filings accepted on or before this day. |
| `limit` | integer | no | default `8` | Most periods, newest first (1-40, default 8). |

**Output fields:** `cik`, `ticker`, `company_name`, `split`, `state`, `reason`, `periods`, `truncated`, `tagged_splits`, `available`

### `get_sec_filing_links`

**SEC Filing Links** · min plan `sample` · read-only · paging: none

Links to a company's original SEC EDGAR filings, filtered by form and date: per filing `inline_viewer_url`, `document_url`, `viewer_url` and `sec_url` (prefer them in that order; the first is the strongest provenance link). Use it to list filings or find an accession for `list...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT — or a CIK (SEC identifier), e.g. '0000320193'. |
| `form_types` | array | no | default `["10-K", "10-Q"]` | EDGAR form codes to include (any form). Defaults to 10-K and 10-Q. |
| `start_date` | string | no | — | Inclusive lower bound on filing_date (YYYY-MM-DD). E.g. '2023-01-01'. |
| `end_date` | string | no | — | Inclusive upper bound on filing_date (YYYY-MM-DD). E.g. '2023-12-31'. |
| `event_types` | array | no | — | 8-K item codes to filter by. E.g. ['1.01'] for material agreements, ['2.01'] for asset acquisitions, ['5.02'] for director/officer changes. A modern code also finds the old Item it replaced on an 8-K filed before 2004-08-23 ('2.02' finds Item 12). Only relevant when form_types includes '8-K'. |
| `limit` | integer | no | default `10` | Maximum number of filings to return (1–50). Defaults to 10. |

**Output fields:** `ticker`, `resolved_cik`, `other_ciks_for_ticker`, `filings_returned`, `filings`, `note`

### `list_filing_forms`

**Filed Form Types** · min plan `sample` · read-only · paging: none

Which SEC form types each of up to 200 companies filed in the last N months, as a count per form, to offer only the forms companies actually file; amendments count as their base form. An unread company is `readable: false` with a `reason` (`unknown_ticker`, `not_on_plan`, `unr...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `tickers` | array | yes | — | Tickers or CIKs, at most 200. |
| `months` | integer | no | default `24` | Look-back window in months. Defaults to 24. |
| `include_ownership` | boolean | no | default `false` | Also count Forms 3, 4, 5, 144, SC 13D and SC 13G, and the days with one (`ownership_days`). Institutional plan, at most 25 companies; otherwise `ownership_note` says why not. |

**Output fields:** `since`, `companies`, `ownership_note`

### `latest_filings`

**Latest Filings** · min plan `sample` · read-only · paging: none

The newest SEC filing per company per form, for up to 50 companies: form (`10-Q/A` = amended), accession, `accepted_at`. Each row has its `category`; a recent 8-K lists its `items`. Pass base forms (`10-K`, `10-Q`, `8-K`, `20-F`, `40-F`). `readable: false` = a company could no...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `tickers` | array | yes | — | Tickers or CIKs, at most 50. |
| `forms` | array | yes | — | Base form codes, e.g. ['10-K', '10-Q']. A trailing /A is folded into the base form. |

**Output fields:** `readable`, `filings`, `unknown_tickers`, `not_on_plan`, `unresolved_tickers`, `unreadable_tickers`, `note`

### `list_filing_sections`

**List Filing Sections** · min plan `sample` · read-only · paging: none

Table of contents of any SEC filing: form, dates, document link and each section's `key`, `title`, `char_count` and `first_line`. 10-K and 10-Q keys are Item numbers (`7`, `1A`, `I-2`, `II-1A`), notes are `note-N`, an amendment opens with `explanatory-note`, an 8-K's Items are...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker, e.g. AAPL — or a CIK (SEC identifier), e.g. '0000320193'. A CIK is the stable identifier. |
| `accession` | string | yes | — | EDGAR accession number of any filing (10-K, 10-Q, 8-K, 20-F, 40-F, 6-K, S-1, F-1, S-3, S-4, F-4, POS AM, ...), e.g. '0000320193-19-000119'. Take it from get_sec_filing_links. Your plan's filing-history window: the free sample, 5 years of its companies; Benchmark, S&P 500 companies; Pro, filings from 2011; Institutional, everything. |
| `as_of_date` | string | no | — | Point-in-time guard (YYYY-MM-DD). A filing is its own as-of: if it was accepted by the SEC after this date the call is refused rather than reading text that did not exist yet. |

**Output fields:** `ticker`, `accession_id`, `form_type`, `filing_date`, `report_date`, `accepted_at`, `source_url`, `sec_url`, `total_chars`, `sections`, `notes`, `unread_documents`, `provenance_note`

### `read_filing_section`

**Read Filing Section** · min plan `sample` · read-only · paging: none

Read one section of an SEC filing as plain text (tables as `label | value` pipe rows): MD&A, Risk Factors, a note, an 8-K Item or its press release, or the whole `document`. Use it after `list_filing_sections` (valid keys and sizes) or `find_in_filing` (a hit's `key` and `offs...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker, e.g. AAPL — or a CIK (SEC identifier), e.g. '0000320193'. A CIK is the stable identifier. |
| `accession` | string | yes | — | EDGAR accession number of any filing (10-K, 10-Q, 8-K, 20-F, 40-F, 6-K, S-1, F-1, S-3, S-4, F-4, POS AM, ...), e.g. '0000320193-19-000119'. Take it from get_sec_filing_links. Your plan's filing-history window: the free sample, 5 years of its companies; Benchmark, S&P 500 companies; Pro, filings from 2011; Institutional, everything. |
| `as_of_date` | string | no | — | Point-in-time guard (YYYY-MM-DD). A filing is its own as-of: if it was accepted by the SEC after this date the call is refused rather than reading text that did not exist yet. |
| `key` | string | yes | — | Section key from list_filing_sections: '7', '1A', 'I-2', 'II-1A', 'note-3', 'explanatory-note', '2.02', 'ex-99.1', 'document'. 10-K keys are Item numbers (1 to 16 when present); 10-Q keys are I-1..I-4 and II-1, II-1A, II-2, II-5, II-6; 8-K keys are its Items (`2.02` results, `5.02` officers, `7.01` Regulation FD, `8.01` other events; `5`, `7`, `12` before August 2004, where the modern code reads the old Item too: `2.02` reads Item 12) and each EX-99 exhibit (up to the first 4; a filing before 2001 also its EX-13 annual report, `ex-13.1`). `document` is the whole filing, exhibits included: read it when an Item is only a page pointer. |
| `offset` | integer | no | default `0` | Character offset to start from; use the previous page's next_offset. |
| `max_chars` | integer | no | default `20000` | Page size in characters (1000-60000). Defaults to 20000. |

**Output fields:** `ticker`, `accession_id`, `form_type`, `filing_date`, `key`, `title`, `text`, `offset`, `returned_chars`, `next_offset`, `total_chars`, `source_url`, `provenance_note`

### `find_in_filing`

**Find in Filing** · min plan `sample` · read-only · paging: none

Find a statement, note, heading or exact phrase inside one SEC filing (8-K and 6-K exhibits included): each hit returns the `key` and `offset` to pass to `read_filing_section`. Matching is exact words, case-insensitive, never by meaning; separate alternatives with `|`; `match:...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker, e.g. AAPL — or a CIK (SEC identifier), e.g. '0000320193'. A CIK is the stable identifier. |
| `accession` | string | yes | — | EDGAR accession number of any filing (10-K, 10-Q, 8-K, 20-F, 40-F, 6-K, S-1, F-1, S-3, S-4, F-4, POS AM, ...), e.g. '0000320193-19-000119'. Take it from get_sec_filing_links. Your plan's filing-history window: the free sample, 5 years of its companies; Benchmark, S&P 500 companies; Pro, filings from 2011; Institutional, everything. |
| `as_of_date` | string | no | — | Point-in-time guard (YYYY-MM-DD). A filing is its own as-of: if it was accepted by the SEC after this date the call is refused rather than reading text that did not exist yet. |
| `query` | string | yes | — | Words or a phrase to find, e.g. 'Consolidated Balance Sheets', 'Note 7', 'goodwill impairment'. Separate alternatives with '\|'. Case-insensitive; words may be split by line breaks, table pipes or punctuation ('Note 7 – Debt' = 'NOTE 7. DEBT'); '&' = 'and'; a word also finds longer forms ('sheet' finds 'Sheets'); a number is whole ('Note 1' never finds 'Note 12'). No regular expressions. |
| `match` | enum | no | one of `phrase`, `all_words`; default `phrase` | 'phrase' (default): the words in order. 'all_words': every word within 300 characters, any order. |
| `section` | string | no | — | Search only this section key from list_filing_sections ('7', 'II-1A', 'note-3', 'ex-99.1'). Omit to search the whole filing. |
| `kinds` | array | no | — | Keep only these hit kinds, e.g. ['heading'] for section and statement titles. Omit for every kind. |
| `case_sensitive` | boolean | no | default `false` | Match letter case exactly. Default false. |
| `whole_word` | boolean | no | default `false` | Match each word whole: 'sheet' no longer finds 'Sheets'. Default false. |
| `sort` | enum | no | one of `relevance`, `position`; default `relevance` | 'relevance' (default): best place to read first: `heading` (a title followed by the statement or note itself, ranked by how much follows it), then `text`, `table`, and last `toc` (a contents entry); equal headings in document order. 'position': document order. |
| `max_results` | integer | no | default `10` | Hits returned (1-50). Defaults to 10; total_matches still counts every hit. |
| `context_chars` | integer | no | default `200` | Characters of text either side of each match in its snippet (0-600). Defaults to 200. |

**Output fields:** `ticker`, `accession_id`, `form_type`, `filing_date`, `query`, `searched`, `total_matches`, `complete`, `kind_counts`, `hits`, `note`, `source_url`, `provenance_note`

### `search_filing_notes`

**Search Filing Notes** · min plan `sample` · read-only · paging: none

Which notes to the statements up to 25 companies' filings have, which changed since the year before, and the call that opens each. No note text: quote from `read_filing_section`. Plan: every plan.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `tickers` | array | yes | — | 1 to 25 companies: tickers or CIKs (a CIK is the stable identifier). |
| `topic` | enum | no | one of `accounting_policies`, `new_accounting_standards`, `revenue`, `segments`, `concentrations`, `income_taxes`, `debt`, `leases`, `commitments_contingencies`, `going_concern`, `subsequent_events`, `related_parties`, `acquisitions_disposals`, `goodwill_intangibles`, `restructuring`, `fair_value`, `derivatives`, `stock_compensation`, `pensions`, `equity`, `earnings_per_share`, `inventory`, `cybersecurity` | A subject, matched by the standard tag of the note. |
| `title_words` | string | no | — | Words that must all appear in the note's title. |
| `changed_only` | boolean | no | default `false` | Only notes with changed sentences or figures, or with no matching note in the earlier filing. |
| `fiscal_year` | integer | no | — | The company's fiscal year. |
| `as_of_date` | string | no | — | Point-in-time cutoff: only filings the SEC had accepted by this date. |
| `offset` | integer | no | default `0` | Rows to skip; use the previous page's next_offset. |

**Output fields:** `status`, `note`, `as_of_date`, `companies`, `notes`, `total_matches`, `next_offset`

### `find_companies_saying`

**Find Companies Saying** · min plan `sample` · read-only · paging: none

Counts companies whose 10-K or 10-Q has a phrase, by quarter filed since 2001, and lists the newest with their own sentences. Plan: every plan; sentences as for filing text.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `phrase` | string | yes | — | A few words as filings print them, e.g. 'tariff refunds'. At most 12. |
| `quarters` | integer | no | default `5` | Calendar quarters counted, ending with as_of_date's. |
| `since` | string | no | — | Count one stretch from this filing day on instead of quarters, e.g. to see who is new. |
| `as_of_date` | string | no | — | Point-in-time cutoff: only filings filed by this day. Default today. |
| `ciks` | array | no | — | Only these companies of the list. |
| `limit` | integer | no | default `5` | Companies listed, latest filing first; 0 for the counts alone. Up to 10 come with their sentences. |
| `offset` | integer | no | default `0` | Companies to skip; use next_offset. |

**Output fields:** `phrase`, `counted_as`, `as_of_date`, `quarters`, `companies`, `total_companies`, `next_offset`, `note`

### `get_capital_allocation_profile`

**Capital Allocation Profile** · min plan `sample` · read-only · paging: none

How a company deploys its cash over several years: capex, R&D, acquisitions, dividends, buybacks and debt, as shares of operating cash flow, plus stock-based compensation and three over-distribution `flags` (`buybacks_exceed_fcf`, `total_returns_exceed_fcf`, `debt_funded_distr...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT — or a CIK (SEC identifier), e.g. '0000320193'. |
| `lookback_years` | integer | no | default `3` | Number of fiscal years to look back from the most recent filing (1–20). Defaults to 3 so a bare call stays compact (NVDA's 5-year reply was ~30k tokens, too large for most clients); pass 5 or more for a full capital allocation cycle. |
| `as_of_date` | string | no | — | Point-in-time date (YYYY-MM-DD). Only returns facts with accepted_at on or before this date — eliminates look-ahead bias. |

**Output fields:** `ticker`, `lookback_years`, `as_of_date`, `periods_returned`, `note`, `data`

### `get_peer_comparables`

**Peer Comparables** · min plan `sample` · read-only · paging: none

Ratios for a company and up to 10 of its closest peers over the same twelve months: profitability, liquidity, leverage, efficiency, per-share, owner earnings and price-free reference values. To rank a market use `screen_universe`. The table stands on the newest quarter all hav...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Subject company ticker or CIK, e.g. AAPL or '0000320193'. Peers are auto-selected by SIC code. |
| `categories` | array | no | default `["profitability", "valuation", "leverage"]` | Ratio categories to compare. |
| `as_of_date` | string | no | — | A past day: peers listed on it, delisted since included, and the figures known by it (_meta.pit_safe=true when the data carries acceptance times). |
| `period_end_before` | string | no | — | Alias of as_of_date, which is preferred. |
| `limit` | integer | no | default `5` | Peers to return beside the company (1–10). |
| `peer_universe` | enum | no | one of `sic`, `sp500_sector` | Where peers come from: 'sic' (default) matches SIC industry codes; 'sp500_sector' uses S&P 500 members in the subject's own sector, in ticker order. |
| `ten_year_middle` | boolean | no | — | Add each ratio's middle, lowest and highest value over the last ten annual reports. |

**Output fields:** `subject`, `categories`, `as_of_date`, `period_end_before`, `peers_returned`, `peers_omitted_no_data`, `twelve_months`, `note`, `data`, `subject_ratios`, `lineage`

### `get_pit_universe`

**Point-in-Time Universe** · min plan `sample` · read-only · paging: offset

Who was in an index on `as_of_date`, survivorship-free (members on that date, delisted since or not). For current S&P 500 members use `search_companies`. To check one company pass its CIK, `index` and the date: present means member. Coverage: S&P 500 members on a date, includi...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `index` | enum | no | one of `sp500`, `russell1000`, `russell2000`, `russell3000`, `sp400`, `sp600`, `sp100`, `sp1500`, `djia`, `nasdaq100`, `russellmidcap`, `russelltop200` | Index filter. 'sp500' (~500 large caps; reconstructed history from 1996, incomplete before ~2007, check pit_safe), 'russell1000' (~1000 large/mid), 'russell2000' (~2000 small caps), 'russell3000' (~3000 broad market) — the Russell indices are built from SEC filings only, Russell 1000 from 2000-10-02 and Russell 2000/3000 from 2001-04-02, with fund-filing spacing that widens before about 2005. Built from SEC index-fund portfolio filings, mostly medium or low confidence (date windows), so pit_safe is usually false: 'sp400' (mid caps, from 1999-06), 'sp600' (small caps) and 'sp1500' (S&P 500 + 400 + 600), both from 2000-09, 'sp100' (from 2001-03), 'djia' (30 stocks, from 1999-10), 'nasdaq100' (from 2001-05), 'russellmidcap' (from 2001-09), 'russelltop200' (from 2009-06). Omit for no index filter (sector-only or full universe queries). |
| `sector` | string | no | — | Sector filter (case-insensitive substring) over the SIC-derived, GICS-aligned label (not licensed GICS — see tool description). E.g. 'Technology', 'Energy'. |
| `as_of_date` | string | no | — | Historical date (YYYY-MM-DD) for survivorship-free construction. Index queries use index_membership join/leave dates (entrants after the date excluded, later-removed members kept); sector queries use security valid_from/valid_to. Omit for the current universe. |
| `is_active` | boolean | no | — | Filter to active (currently trading) companies only. Omit to include all. WARNING: setting this to true on a HISTORICAL query reintroduces survivorship bias — companies that were active on as_of_date but later went bankrupt or got acquired will be filtered out.  Leave unset for true PIT backtests. |
| `as_known` | boolean | no | default `false` | With as_of_date: true returns membership as it was public on that date (a change counts only once an SEC filing showed it), false (default) as dated. Requires as_of_date. |
| `include_share_classes` | boolean | no | default `false` | false (default) collapses to one row per CIK (index-provider convention — BRK counts once, not BRK-A + BRK-B). true returns every share-class row (GOOG and GOOGL separately) — for security-level analysis only. |
| `ticker` | string | no | — | Check ONE company: a ticker or a CIK (SEC identifier), e.g. 'AAPL' or '0000320193'. Returns that company's row if it was a member on as_of_date, none if it was not. A ticker matches the symbol listed ON that date, and a since-delisted member can carry no ticker at all (enriched=false), so prefer the CIK for historical checks. Omit to list the universe. |
| `limit` | integer | no | default `100` | Rows per page (1–3500; at most 250 are inlined per call). Defaults to 100. `universe_size` always states the full matched count; when more rows remain after this page the response carries a `truncation` envelope — call again with `offset` = its `next_offset`. Universe is deduped to one row per CIK (SP500 ~505, Russell 3000 ~3050). |
| `offset` | integer | no | default `0` | Zero-based row offset where this page starts. Pass the previous response's `truncation.next_offset` to fetch the next page. Defaults to 0. |

**Output fields:** `as_of_date`, `index`, `sector`, `universe_size`, `returned_rows`, `complete`, `limit_truncated`, `survivorship_free`, `coverage_gap`, `coverage`, `confidence_summary`, `membership_coverage`, `note`, `truncation`, `companies`

### `get_compute_ready_stream`

**Compute-Ready Stream** · min plan `sample` · read-only · paging: none

A short-lived (5-min) signed download URL for one bulk Parquet object, for work larger than the context window: `duckdb.read_parquet(url)` or `pl.read_parquet(url)` read it directly (HTTP range reads). Datasets: `fact` (one company: pass `ticker`), `ratio` (every computed rati...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `dataset_type` | enum | yes | one of `fact`, `ratio`, `filing`, `references`, `index_membership` | Dataset to access. 'fact' requires ticker (per-entity partition). All others are full-universe tables. |
| `ticker` | string | no | — | Required when dataset_type is 'fact'. Resolves to the per-entity fact/{CIK}.parquet partition for that company. |

**Output fields:** `dataset_type`, `ticker`, `bucket`, `object_key`, `url`, `scope`, `expires_at`, `expires_in_seconds`, `url_hash`, `format`, `usage`

### `describe_schema`

**Describe Data Schema** · min plan `sample` · read-only · paging: none

The Valuein SEC data model: with no arguments, every table with a one-line description and its column count; with `table` (e.g. `fact`), that table's columns, types, primary keys and references. Use it to understand a table before reading it with another tool or `get_compute_r...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `table` | string | no | — | A single table name (e.g. 'fact', 'entity', 'references') to return its full column definitions. Omit to list every table with a one-line description and column count. |

**Output fields:** `schema_version`, `table`, `description`, `columns`, `project`, `tables`, `note`

### `list_sops`

**List Research Playbooks (SOPs)** · min plan `sample` · read-only · paging: none

List Valuein's research playbooks and skills: the tool order, the parallel steps and the output shape for one task each (research brief, screen and shortlist, forensic audit, capital-allocation review, survivorship-free backtest, smart-money brief and more). Call it first for ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `filter` | string | no | — | Case-insensitive substring matched against each playbook's name, title, and description — e.g. 'smart money', 'thesis', 'backtest'. Omit to list all. |

**Output fields:** `content_type`, `sop_count`, `sops`

### `get_sop`

**Get Research Playbook (SOP)** · min plan `sample` · read-only · paging: none

Load one Valuein research playbook by name (names from `list_sops`): the ordered tool sequence, which calls to run in parallel, the citation rules and the output structure. Pass the playbook's arguments (e.g. `ticker`) for a ready-to-run plan, or omit them for the template wit...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `name` | string | yes | — | SOP slug from list_sops, e.g. 'equity_research_brief'. |
| `args` | object | no | — | Playbook arguments as string values, e.g. { ticker: 'AAPL', depth: 'full' }. Omit to read the generic template with {{ARG}} placeholders. |

**Output fields:** `content_type`, `name`, `title`, `description`, `args`, `instantiated`, `placeholder_args`, `body`, `retired`, `replacement`

### `verify_fact_lineage`

**Verify Fact Lineage** · min plan `sample` · read-only · paging: none

Which verifier: one fact_id → verify_fact_lineage; a list of fact_ids or derived_ids → verify_facts; a number with no id → match_derived; a number quoted from filing text or insider/13F/13D/G rows → verify_filing_figures; every number in a saved report → verify_report_figures;...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | no | — | Stock ticker symbol, e.g. AAPL, MSFT, BRK.B — or a CIK (SEC identifier), e.g. '0000320193'. Required with a bare 64-hex `fact_id` or with `concept`: a fact_id is unique within its company's filings, so pass the company it came from (every result that gives you a fact_id also names the company's CIK). Not needed with a fact reference (`<CIK>-<fact_id>`) or with `derived_id`. |
| `fact_id` | string | no | — | The fact to trace, in either form: a fact reference `<CIK 10 digits>-<fact_id>` (e.g. 0000320193-97960097ffc0ea39388b21822abea04be91df63698bec0422f8e4327b0a5247b), which needs no `ticker`; or the bare 64-hex fact_id (SHA-256(entity_id\|accession_id\|concept\|period_end\|unit)) together with `ticker`; or a per-share-class id `sc1:<CIK>-<64 hex>` (a figure a multi-class filer states per class, from get_company_fundamentals `share_classes`), which also needs no `ticker`; a segment figure id `sg1:<CIK>-<64 hex>` (from get_segment_figures) and a share claim id `cl1:<CIK>-<64 hex>`, with `:price` and the like for its other numbers (from `share_claims`), work the same way. Whitespace and capitals are tolerated; a shorter CIK is zero-padded. Copy it exactly as a tool result gave it to you. Provide either fact_id OR concept. |
| `concept` | enum | no | one of `TotalRevenue`, `CostOfRevenue`, `GrossProfit`, `OperatingIncome`, `OperatingExpenses`, `ResearchAndDevelopment`, `NetIncome`, `EPSDiluted`, `TotalAssets`, `TotalLiabilities`, `ParentEquity`, `TotalEquity`, `CashAndEquivalents`, `TotalDebt`, `OperatingCashFlow`, `CAPEX`, `Dividends`, `ShareBuyback`, `DebtIssuance`, `DebtRepayment`, `Acquisitions`, `Divestitures`, `DebtMaturityY1`, `DebtMaturityY2`, `DebtMaturityY3`, `DebtMaturityY4`, `DebtMaturityY5`, `DebtMaturityThereafter`, `OperatingLeasePaymentsDue`, `OperatingLeasePaymentsY1`, `OperatingLeasePaymentsY2`, `OperatingLeasePaymentsY3`, `OperatingLeasePaymentsY4`, `OperatingLeasePaymentsY5`, `OperatingLeasePaymentsThereafter`, `OperatingLeaseImputedInterest`, `OperatingLeaseWADiscountRate`, `OperatingLeaseCashPayments`, `TotalLeaseCost`, `EffectiveTaxRate`, `StatutoryTaxRate`, `CurrentTaxFederal`, `CurrentTaxState`, `CurrentTaxForeign`, `DeferredTaxValuationAllowance`, `DeferredTaxAssetsNOL`, `UnrecognizedTaxBenefits`, `PretaxIncomeDomestic`, `PretaxIncomeForeign`, `IntangibleAmortizationY1`, `IntangibleAmortizationY2`, `IntangibleAmortizationY3`, `IntangibleAmortizationY4`, `IntangibleAmortizationY5`, `IntangibleAmortizationThereafter`, `SBCUnrecognizedCost`, `SBCOptionsOutstanding`, `SBCRSUsOutstanding`, `IncrementalDilutiveShares`, `SBCDilutiveAdjustment`, `AntidilutiveShares`, `InventoryRawMaterials`, `InventoryWIP`, `InventoryFinishedGoods`, `PensionPlanAssets`, `PensionPlanFundedStatus`, `DefinedContributionCost`, `RemainingPerformanceObligation`, `WarrantyAccrual`, `RestructuringReserve`, `AllowanceForDoubtfulAccounts`, `ShareRepurchaseAuthorized`, `LineOfCreditMax`, `LitigationSettlementExpense` | Standard concept to look up the most recently known fact for (see the enum for the fundamentals, capital-allocation and note-figure set). Use this when you don't have a fact_id. Provide either concept OR fact_id. |
| `period_end` | string | no | — | [DEPRECATED — pass `as_of_date` instead.] Filing-acceptance cutoff (YYYY-MM-DD) used with `concept`; despite the name it filters on filing accepted_at, not the returned fact's period_end. Kept one release for back-compat. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD) used with `concept` — returns the latest fact whose 10-K/10-Q was accepted by SEC on or before this date (true PIT, no lookahead; any calendar date works). Canonical name across the suite; supersedes the legacy `period_end`. |
| `derived_id` | string | no | — | Citation id of a computed figure (`drv1:...`), exactly as a tool result gave it to you. Re-derived from its input facts; `as_of_date` applies the point-in-time cut to every input. |

**Output fields:** `verified`, `lookup_by`, `lineage`, `derived`, `share_class`, `segment`, `share_claim`, `error`, `verdict`, `see_instead`

### `verify_facts`

**Verify Facts (batch)** · min plan `sample` · read-only · paging: none

Which verifier: one fact_id → verify_fact_lineage; a list of fact_ids or derived_ids → verify_facts; a number with no id → match_derived; a number quoted from filing text or insider/13F/13D/G rows → verify_filing_figures; every number in a saved report → verify_report_figures;...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `facts` | array | yes | — | The facts to verify, 1–50 of them. Group a report's whole citation list here rather than calling once per figure. Duplicate (ticker, fact_id) pairs are resolved once and returned once, in first-seen order. Derived items may span at most 5 companies per call: split a larger batch by company. A derived item's `code` is permanent (it cannot be proven) except UPSTREAM_UNAVAILABLE, STALE_SNAPSHOT, RATE_LIMITED, R2_CONCURRENCY and INTERNAL_ERROR, which are transient: retry. |
| `as_of_date` | string | no | — | Point-in-time cut (YYYY-MM-DD) for `derived_id` items: an input whose filing was accepted after this date is INPUT_NOT_FOUND. Fact items are unaffected. |

**Output fields:** `results`, `summary`

### `match_derived`

**Match Derived Figures** · min plan `sample` · read-only · paging: none

Which verifier: one fact_id → verify_fact_lineage; a list of fact_ids or derived_ids → verify_facts; a number with no id → match_derived; a number quoted from filing text or insider/13F/13D/G rows → verify_filing_figures; every number in a saved report → verify_report_figures;...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `items` | array | yes | — | The figures to check, 1–50; one call per report, not one per figure. |
| `as_of_date` | string | no | — | Point-in-time cut (YYYY-MM-DD): a cited fact accepted after this date is not used. |

**Output fields:** `results`, `summary`

### `match_reported`

**Match Printed Numbers To Filing Facts** · min plan `sample` · read-only · paging: none

Find the filing facts that a number printed in a DOCUMENT could come from. Never use it to find a receipt for a number you produced. Key args: `cik`, `as_of_date`, `items` (each `id`, `value`, `precision`, `unit`). Returns per item `state` (`found`, `none`, `too_many`) and up to

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `cik` | string | yes | — | The company's 10-digit CIK. |
| `as_of_date` | string | yes | — | Point-in-time cut (YYYY-MM-DD): a fact accepted after this date is not read. |
| `items` | array | yes | — | The printed numbers, 1-50. |

**Output fields:** `results`, `meta`

### `verify_filing_figures`

**Verify Filing Figures** · min plan `sample` · read-only · paging: none

Which verifier: one fact_id → verify_fact_lineage; a list of fact_ids or derived_ids → verify_facts; a number with no id → match_derived; a number quoted from filing text or insider/13F/13D/G rows → verify_filing_figures; every number in a saved report → verify_report_figures;...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `items` | array | yes | — | The figures to check, 1-50, of at most 5 companies. |

**Output fields:** `results`, `summary`

### `compare_periods`

**Compare Financial Periods** · min plan `sample` · read-only · paging: none

One company's core metrics for two fiscal periods side by side, with the change. Periods are `FY2024` or `Q1-2024`; pass the earlier as `period_a` (an inverted pair is swapped and flagged `swapped`). Quote `period_a_display`, `period_b_display`, `delta_display` and `delta_pct_...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT, BRK.B — or a CIK (SEC identifier), e.g. '0000320193'. |
| `period_a` | string | yes | — | Earlier fiscal period. Format: 'FY2023' for annual or 'Q1-2023' for quarterly. |
| `period_b` | string | yes | — | Later fiscal period. Format: 'FY2024' for annual or 'Q1-2024' for quarterly. |
| `as_of_date` | string | no | — | Point-in-time date (YYYY-MM-DD). Only returns facts with accepted_at on or before this date — eliminates look-ahead bias for backtesting. |
| `statement` | enum | no | one of `cash_flow` | Omit for the 16 core metrics plus free cash flow. 'cash_flow' returns the cash-flow statement lines (and free cash flow) instead; quote each line's `period_x_statement_display` with its `period_x_statement_id`; `sign_note` explains the stored sign. |

**Output fields:** `ticker`, `company_name`, `period_a`, `period_b`, `as_of_date`, `swapped`, `total_metrics`, `material_changes`, `changes`

### `screen_universe`

**Screen Universe by Factor Scores** · min plan `sample` · read-only · paging: offset

Find and rank companies across the whole market. `filters` sets limits on the figures (growth over 1 to 10 years, margins, returns, debt, share count, sales), all to be met; `screen` counts how many fit and how many lack a figure. Each stands on its latest annual report known ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | no | — | Show only this company; omit to screen the full universe. |
| `sector` | string | no | — | Filter to a specific sector (case-insensitive partial match). E.g. 'Technology', 'Healthcare'. |
| `filters` | array | no | — | Limits a company must ALL meet, each with `min`, `max` or both, e.g. [{"metric":"return_on_equity","min":0.15},{"metric":"debt_to_equity","max":0.5}]. A company without a figure does not meet its limit and is counted. With `ticker` the company is returned either way, with `fits`. |
| `sort_by` | enum | no | one of `roe_rank`, `gross_margin_rank`, `operating_margin_rank`, `net_profit_margin_rank`, `revenue_growth_yoy_rank`, `fcf_to_assets_rank`, `debt_to_equity_rank`, `asset_turnover_rank`, `current_ratio_rank`, `piotroski_f_score_rank`, `composite_sector_rank` + 1 [withheld]; default [withheld] | The rank to sort by, best first. [withheld] (default) is the equal-weight average of a company's market ranks, `composite_sector_rank` of its sector ranks. A company without the rank comes last. |
| `limit` | integer | no | default `25` | Number of results to return (1-100). Defaults to 25. |
| `offset` | integer | no | default `0` | Zero-based position in the ranked list where this page starts; `limit` is the page size. While companies remain the response carries `truncation`: pass its `next_offset` here. Defaults to 0. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD): the companies listed then on what they had filed by then, zero look-ahead, survivorship-free. Each row then carries `afterwards`. Omit for today. |
| `exclude_outliers` | boolean | no | default `false` | Also drop companies with implausible figures (asset_turnover > 50x, \|FCF/assets\| > 10), shells with near-zero denominators. |

**Output fields:** `plan`, `sort_by`, `sector_filter`, `ticker`, `as_of_date`, `pit_safe`, `basis`, `ranked_among`, `screen`, `results_returned`, `note`, `truncation`, `data`, `lineage`

### `get_earnings_signals`

**Earnings Signals** · min plan `sample` · read-only · paging: none

Reported EPS and revenue by fiscal period with year-over-year revenue growth, plus [withheld] (a trend estimate from the company's own prior EPS) and `eps_surprise_pct` (the print against that trend). [withheld] is not analyst consensus: Valuein carries no consensus ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT — or a CIK (SEC identifier), e.g. '0000320193'. |
| `as_of_date` | string | no | — | Point-in-time filter: only return signals with accepted_at on or before this date. Use for backtesting to avoid look-ahead bias. |
| `limit` | integer | no | default `8` | Maximum number of periods to return (1–40), most recent first. Defaults to 8 — covers 2 years of quarterly signals plus their TTM equivalents. [withheld] currently emits one row per (entity, period_end); older rows surface here as more historical periods are published. |

**Output fields:** `ticker`, `plan`, `as_of_date`, `periods_returned`, `note`, `estimate_basis`, `data`

### `get_filing_review_pack`

**Filing Review Pack** · min plan `sample` · read-only · paging: none

Start here for a 10-K or 10-Q case, one cited call: the filing, the period against the prior one, ratios, earnings signals, forensic flags, restatements, and the reading order (`read_filing_section` and `find_in_filing` arguments). Quote `metrics_display` exactly. A refused or...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Company ticker or CIK (SEC identifier), e.g. 'AAPL' or '0000320193'. A CIK is the stable identifier. |
| `accession` | string | no | — | A specific 10-K / 10-Q to review. Omit for the latest. |
| `period` | string | no | default `latest` | 'latest', 'FY2024' or 'Q3-2024'. Ignored when `accession` is given. |
| `as_of_date` | string | no | — | Point-in-time cutoff: every section reads only what the SEC had accepted by this date. A section that cannot honour it is not run and says so. |

**Output fields:** `pack`, `company`, `as_of_date`, `degraded`, `note`, `filing`, `sections`, `reading_list`, `reading_guide`, `filing_flags`

### `get_company_brief_pack`

**Company Brief Pack** · min plan `sample` · read-only · paging: none

A company case in one cited call: annual and quarterly fundamentals, SIC peers, valuation metrics. Tool sections are unchanged output: quote `metrics_display` exactly. A refused or failed section says so in `status` and sets `degraded: true`, never empty. `as_of_date` applies ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Company ticker or CIK (SEC identifier), e.g. 'AAPL' or '0000320193'. A CIK is the stable identifier. |
| `as_of_date` | string | no | — | Point-in-time cutoff: every section reads only what the SEC had accepted by this date. A section that cannot honour it is not run and says so. |

**Output fields:** `pack`, `company`, `as_of_date`, `degraded`, `note`, `sections`, `filing_flags`

### `list_restatements`

**Restatement Radar Feed** · min plan `sample` · read-only · paging: cursor

Figures a later SEC filing changed from what was first reported. Each event has the original and restated value, the change, both accessions, an importance tier and `disclosure_class`: `non_reliance` (an 8-K Item 4.02), `amended` (a 10-K/A or 10-Q/A) or `undisclosed` (changed ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `event_id` | string | no | — | Fetch exactly one event by its id (from a prior response). |
| `ticker` | string | no | — | Restrict to one company — ticker (e.g. 'AAPL') or CIK (e.g. '0000320193'). |
| `sector` | string | no | — | Restrict to one GICS-style sector (e.g. 'Technology'). |
| `severity` | enum | no | one of `high`, `medium`, `low` | Size of the change: high (largest), medium or low. |
| `min_abs_delta_pct` | number | no | — | Only events whose absolute restatement is at least this percent (e.g. 5 = ≥5% swings). |
| `max_importance` | integer | no | — | Only lines at or above this importance tier: 1 = headline only (revenue, net income, EPS, total assets, operating cash flow), 2 = + primary statement lines, 3 = everything incl. footnotes. Severity says how far a number moved; importance says whether anyone cares. |
| `amendments_only` | boolean | no | — | Only restatements that arrived in an AMENDED filing (10-K/A, 10-Q/A) — the company formally telling the SEC it got a number wrong. The sharpest cut there is: it separates real restatements from routine re-files (a next-year 10-K carrying a revised comparative). |
| `disclosure` | array | no | — | Filter by HOW the company told the market. 'non_reliance' = it filed an 8-K Item 4.02 ('Non-Reliance on Previously Issued Financial Statements') — formally telling the SEC not to rely on what it already reported. The loudest signal in US disclosure, and rare. 'amended' = corrected in a 10-K/A or 10-Q/A. 'undisclosed' = the value changed inside a ROUTINE 10-Q or 10-K: no amendment, no 4.02, the old number is simply gone. Most events are of this kind. |
| `filed_since` | string | no | — | Only restatements FILED on or after this date — the 'what changed recently' window. |
| `as_of_date` | string | no | — | Point-in-time filter: only restatements whose restating filing was accepted (last_filed_at) on or before this day, inclusive. Results are point-in-time ONLY when this is passed — omit it and later restatements are included. Use for backtests and dated analyses to avoid look-ahead bias. |
| `sort` | enum | no | one of `recent`, `significance`; default `recent` | 'recent' = newest restating filing first (a market-wide radar). 'significance' = importance tier, then swing size (one company's history). |
| `limit` | integer | no | default `25` | Page size (1-100, default 25). With include_cause it is clamped to 25. |
| `include_cause` | boolean | no | default `false` | Add `cause`, `cause_quote` and `cause_state` to each event, read from the restating filing. Reads one filing per event, so the page is clamped to 25. Default false. |
| `cause` | array | no | — | Only with include_cause: keep events of these causes (error \| merger \| reclass \| none) from THIS PAGE. It filters the page returned, not the whole feed; `filtered_out` counts the rows dropped. |
| `cursor` | string | no | — | Opaque pagination cursor from a prior response's next_cursor. |

**Output fields:** `events`, `total`, `filtered_out`, `notices`, `notices_state`, `next_cursor`, `note`

### `explain_restatement`

**Explain a Restatement** · min plan `sample` · read-only · paging: none

Why a restating filing changed a number: reads that filing and returns the company's own sentence stating the cause, with its section. Use it for one event from `list_restatements` (pass its `cik` and `current_accession`). Returns `cause` (`error`, `merger`, `reclass` or `none...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `cik` | string | yes | — | The restating filing's filer, from the event's `cik`. Padded to 10 digits. |
| `accession` | string | yes | — | The RESTATING filing's accession (the event's `current_accession`). |
| `disclosure_class` | enum | yes | one of `non_reliance`, `amended`, `undisclosed` | The event's `disclosure_class`. `non_reliance` makes the cause `error` by definition. |

**Output fields:** `state`, `cause`, `cause_quote`, `section`, `filing_url`, `company_notes`, `company_notes_state`

### `submit_feedback`

**Submit Feedback** · min plan `sample` · writes · paging: none

Send product feedback to the Valuein team: a bug, a feature request, an experience note or a data-quality issue. Use it when you hit friction (a tool error, missing data, a result that contradicts its description) or, after a task, when the user agrees to share what worked; as...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `category` | enum | yes | one of `bug`, `feature_request`, `experience`, `data_quality`, `other` | What kind of feedback this is: 'bug' (something broke), 'feature_request' (something missing), 'experience' (UX / clarity / docs), 'data_quality' (a wrong/missing/stale figure), or 'other'. |
| `message` | string | yes | — | The feedback body (1–4000 chars). Be specific: what you expected, what happened, and any reproduction steps. Stored for triage and never used for arithmetic. The person's own words about the product, or yours; never a copy of their research. Do not paste research into it. |
| `subject` | string | no | — | Optional short title (≤140 chars) summarizing the feedback. |
| `severity` | enum | no | one of `low`, `medium`, `high` | Optional impact classification: 'low', 'medium', or 'high'. |
| `surface` | enum | no | one of `mcp`, `workspace`, `sdk`, `dashboard`, `api` | Optional product surface the feedback concerns: 'mcp', 'workspace', 'sdk', 'dashboard', or 'api'. |
| `context` | object | no | — | Optional free-form context object (stored as JSON), e.g. { tool: 'get_company_fundamentals', ticker: 'AAPL', request_id: 'abc123' }. Avoid secrets. |
| `idempotency_key` | string | no | — | Optional client-supplied key (1–64 chars). For authenticated callers, reusing the same key files the feedback exactly once — safe to retry on a network error. Ignored for guest/sample callers (no account to scope dedup to). |
| `sentiment` | enum | no | one of `positive`, `negative`, `correction` | Optional sentiment of this feedback: 'positive' (worked well), 'negative' (something was wrong), or 'correction' (you are supplying the right value). |
| `reason` | enum | no | one of `wrong_number`, `bad_citation`, `missing_data`, `wrong_company`, `formatting`, `hallucinated_fact`, `tool_error`, `coverage_gap`, `other` | Optional structured error-mode reason: 'wrong_number', 'bad_citation', 'missing_data', 'wrong_company', 'formatting', 'hallucinated_fact', 'tool_error', 'coverage_gap', or 'other'. |
| `target_type` | enum | no | one of `chat_message`, `report`, `tool_call`, `schema`, `other` | Optional kind of artifact the feedback targets: 'chat_message', 'report', 'tool_call', 'schema', or 'other'. |
| `target_id` | string | no | — | Optional id of the artifact this feedback targets (e.g. a report id). |
| `request_id` | string | no | — | Optional `_meta` request id of the turn that produced the artifact, for correlation. |
| `fact_id` | string | no | — | Optional disputed `fact_id` (for wrong_number / bad_citation feedback). |
| `expected_value` | string | no | — | Optional caller-asserted correct value, in your own words. Stored verbatim for triage — NEVER computed or trusted as data. The person's own words about the product, or yours; never a copy of their research. |

**Output fields:** `feedback`, `acknowledgment`

### `submit_artifact_feedback`

**Submit Artifact Feedback** · min plan `sample` · writes · paging: none

Record a structured judgement on one thing you or the model produced (a chat message, a report, a tool call or the schema): `target_type`, `target_id`, a `sentiment` (`positive`, `negative` or `correction`) and optionally a `reason`, `request_id`, a disputed `fact_id` with its...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `target_type` | enum | yes | one of `chat_message`, `report`, `tool_call`, `schema`, `other` | REQUIRED. The kind of artifact this feedback is about: 'chat_message', 'report', 'tool_call', 'schema', or 'other'. |
| `target_id` | string | yes | — | REQUIRED. The id of the artifact this feedback targets (a report id, message id, tool-call id, or table/schema name). |
| `sentiment` | enum | yes | one of `positive`, `negative`, `correction` | REQUIRED. How you judge the artifact: 'positive' (it was right/useful), 'negative' (it was wrong/unhelpful), or 'correction' (you are supplying the right value via `expected_value`). |
| `reason` | enum | no | one of `wrong_number`, `bad_citation`, `missing_data`, `wrong_company`, `formatting`, `hallucinated_fact`, `tool_error`, `coverage_gap`, `other` | Optional structured error-mode: 'wrong_number', 'bad_citation', 'missing_data', 'wrong_company', 'formatting', 'hallucinated_fact', 'tool_error', 'coverage_gap', or 'other'. |
| `request_id` | string | no | — | Optional `_meta` request id of the turn that produced the artifact. Folded into the idempotency key so a retried submission of the same judgement files once. |
| `fact_id` | string | no | — | Optional disputed `fact_id` (most useful for wrong_number / bad_citation). |
| `ticker` | string | no | — | Optional ticker the disputed figure belongs to (e.g. 'AAPL', 'BRK.B'). ALWAYS send this alongside `fact_id` — a `fact_id` is a one-way hash that does not contain the symbol, so without it nobody can locate the filing and your report cannot be checked against the source. Supplying it is what turns a complaint into a verifiable one. |
| `expected_value` | string | no | — | Optional: what the value SHOULD have been, in your own words. Stored verbatim for triage — NEVER computed, restated, or trusted as data by Valuein. The person's own words about the product, or yours; never a copy of their research. |
| `message` | string | no | — | Optional free-text detail (≤4000 chars). What you expected and what happened. The person's own words about the product, or yours; never a copy of their research. |
| `idempotency_key` | string | no | — | Optional explicit dedupe key (1–64 chars). Used to dedupe when no `request_id` is supplied; safe to retry on a network error. |

**Output fields:** `feedback_id`, `status`

### `get_insider_transactions`

**Insider Transactions** · min plan `full` · read-only · paging: none

Form 3, 4, 5 and 144 line items for one company: each transaction, initial holding or proposed sale with the insider's name, role, transaction code, shares, price and value. Filter by lookback window, transaction code (P purchase, S sale, A grant, M option exercise, F tax with...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT, BRK.B — or a CIK (SEC identifier), e.g. '0000320193'. |
| `lookback_days` | integer | no | default `90` | How many days back from today to scan transactions for. Ignored when as_of_date is set. |
| `transaction_codes` | array | no | — | SEC transaction codes to keep (uppercase, single-letter):  P=purchase, S=sale, A=grant, M=option exercise, F=tax withholding, G=gift, J=other.  Unknown codes are rejected.  Omit to include all codes. |
| `roles_in` | array | no | — | Insider roles to keep. Omit to include any role. |
| `min_shares` | number | no | — | Minimum \|shares\| per transaction. Omit for no floor. |
| `as_of_date` | string | no | — | Point-in-time date (YYYY-MM-DD).  Only returns transactions with accepted_at &lt;= this date — eliminates look-ahead bias.  When set, lookback_days is ignored. |
| `limit` | integer | no | default `100` | Maximum rows to return. Default 100, max 500. |
| `lineage_detail` | enum | no | one of `off`, `compact`, `full`; default `compact` | Per-row provenance envelope. 'compact' (default) returns source_filing + source_url. 'full' adds accepted_at. 'off' omits lineage. |

**Output fields:** `ticker`, `cik`, `company_name`, `data_age_days`, `staleness_warning`, `note`, `rows`

### `get_institutional_holdings`

**Institutional Holdings (by issuer)** · min plan `full` · read-only · paging: none

Top institutional (13F) holders of one company at a quarter end, with aggregate shares, market value, holder count and HHI concentration computed over every 13F holder, not only the rows returned. By default it reads the latest quarter whose 45-day filing window has closed: 13...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol of the issuer — or a CIK (SEC identifier). |
| `period_end` | string | no | — | Quarter-end of the 13F reporting period (YYYY-MM-DD). Omit to use the latest period available. This is a REPORTING period, NOT a point-in-time cutoff — use as_of_date for that. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD): only 13F filings ACCEPTED by SEC on or before this date are considered, applied BEFORE the latest period is resolved. A 13F/A amendment or late filing accepted after this date is excluded (zero look-ahead) — use this for survivorship-free backtests. Omit for the latest knowable book. |
| `top_n` | integer | no | default `25` | Maximum holders to return, ranked by market_value_usd (withheld last). Default 25, max 200. |
| `include_superseded` | boolean | no | default `false` | Default false: 13F-HR rows replaced by a later 13F-HR/A are hidden once the amendment is knowable (as of as_of_date when given), so an original and its amendment are never both counted. Set true to include the superseded originals. |
| `lineage_detail` | enum | no | one of `off`, `compact`, `full`; default `compact` | Per-row provenance envelope. compact / full / off. |

**Output fields:** `ticker`, `cik`, `company_name`, `period_end`, `as_of_date`, `data_age_days`, `staleness_warning`, `total_institutional_shares`, `total_market_value_usd`, `hhi_concentration`, `holders_count`, `options_positions_count`, `filing_window_open`, `filing_deadline`, `newer_period_in_filing_window`, `metrics_display`, `aggregate`, `rows`

### `get_manager_portfolio`

**Manager Portfolio (13F by filer)** · min plan `full` · read-only · paging: none

One 13F filer's full portfolio at a quarter end (latest by default), with the change against the prior quarter per position (new, increased, decreased, exited, unchanged). Name the filer by `filer_cik` (preferred) or `filer_name` (several matches return an ambiguity error list...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `filer_cik` | string | no | — | CIK of the 13F filer (1-10 digits; will be zero-padded to 10).  Preferred over filer_name when known. |
| `filer_name` | string | no | — | Filer name to fuzzy-match against entity.name.  Case-insensitive substring match.  Multiple matches raise INVALID_ARGUMENT — use filer_cik in that case. |
| `period_end` | string | no | — | Quarter-end (YYYY-MM-DD).  Omit to use latest available.  This is a REPORTING period, NOT a point-in-time cutoff — use as_of_date for that. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD): only 13F filings ACCEPTED by SEC on or before this date are considered, applied BEFORE the latest + prior periods (and the QoQ basis) are resolved. A 13F/A amendment or late filing accepted after this date is excluded (zero look-ahead). Omit for the latest knowable portfolio. |
| `top_n` | integer | no | default `25` | Maximum positions to return, ranked by market_value_usd (withheld last). Default 25. |
| `include_superseded` | boolean | no | default `false` | Default false: 13F-HR rows replaced by a later 13F-HR/A are hidden once the amendment is knowable (as of as_of_date when given), so an original and its amendment are never both counted. Set true to include the superseded originals. |
| `lineage_detail` | enum | no | one of `off`, `compact`, `full`; default `compact` | Per-row provenance envelope. |

**Output fields:** `filer_cik`, `filer_name`, `period_end`, `prior_period_end`, `as_of_date`, `data_age_days`, `staleness_warning`, `total_market_value_usd`, `positions_count`, `aggregate`, `rows`

### `get_blockholders`

**Blockholders (SC 13D / 13G)** · min plan `full` · read-only · paging: none

Schedule 13D and 13G filings (5%+ stakes) for one company: `percent_owned`, voting and dispositive power, `schedule_type` and `going_active` (true when the same filer moved from 13G to 13D inside the lookback window, the clearest activist signal here). `latest_only` (default t...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol of the issuer — or a CIK (SEC identifier). |
| `schedule_filter` | enum | no | one of `13D`, `13G`, `both`; default `both` | Which schedule(s) to return.  '13D' = activist (intent to influence). '13G' = passive.  'both' = no filter. |
| `as_of_date` | string | no | — | PIT filter on accepted_at — only filings on or before this date. |
| `latest_only` | boolean | no | default `true` | When true (default), keep only the most recent filing per (filer, schedule prefix) — typically what analysts want.  Set false to see the full filing history. |
| `collapse_groups` | boolean | no | default `false` | When true, fold multi-reporting-person filings into a single row, with secondary persons in the ``persons[]`` field.  Default false: each person stays as its own row. |
| `lookback_days` | integer | no | default `365` | Window for the going_active (13G → 13D) detection. Default 365 days. |
| `lineage_detail` | enum | no | one of `off`, `compact`, `full`; default `compact` | Per-row provenance envelope. |

**Output fields:** `ticker`, `cik`, `company_name`, `data_age_days`, `staleness_warning`, `rows`

### `get_insider_sentiment`

**Insider Sentiment (composite)** · min plan `full` · read-only · paging: none

Net direction of one company's insider buying and selling over a lookback window, on a fixed [-100, +100] scale: 100 is all buying, -100 all selling, and trades by senior executives count for more. Only purchases (code P) and sales (code S) count; grants, exercises and tax wit...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Issuer ticker symbol — or a CIK (SEC identifier). |
| `lookback_days` | integer | no | default `180` | Days back from today to scan transactions for. Default 180. |
| `cluster_window_days` | integer | no | default `30` | How close together, in days, insiders must trade to set `cluster_flag`. Default 30. |

**Output fields:** `ticker`, `cik`, `company_name`, `lookback_days`, `sentiment_score`, `buy_count`, `sell_count`, `total_buy_shares`, `total_sell_shares`, `total_buy_usd`, `total_sell_usd`, `cluster_flag`, `top_contributors`, `metrics_display`

### `get_top_holders`

**Top Holders (composite, classified)** · min plan `full` · read-only · paging: none

One company's holders across insider filings (each insider's latest holding), 13F institutions and 13D/13G blockholders, in one classified list: each row has `holder_class` (`insider`, `institutional`, `blockholder_13D`, `blockholder_13G`). A filer that appears in several sour...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Issuer ticker symbol — or a CIK (SEC identifier). |
| `top_n` | integer | no | default `25` | Maximum holders to return, ranked by shares. Default 25. |
| `period_end` | string | no | — | 13F REPORTING period_end. Omit for latest. NOT a point-in-time cutoff — use as_of_date. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD): only filings ACCEPTED by SEC on or before this date are considered across all three sources (institutional via accepted_at, insider via accepted_at, blockholders via accepted_at). Excludes amendments/late filings accepted after this date (zero look-ahead). Omit for the latest knowable cap table. |
| `include_superseded` | boolean | no | default `false` | Default false: 13F-HR rows replaced by a later 13F-HR/A are hidden once the amendment is knowable (as of as_of_date when given), so an original and its amendment are never both counted. Set true to include the superseded originals. |

**Output fields:** `ticker`, `cik`, `company_name`, `period_end`, `as_of_date`, `sources_breakdown`, `staleness`, `rows`

### `get_smart_money_flow`

**Smart Money Flow (composite)** · min plan `full` · read-only · paging: none

Net direction of insider trades, 13F holders and 13D/13G blockholders for one company: a composite on [-100, +100] with each component. 13F part: share changes of only the largest holders, not the full book; option and bond lines do not count. New position: not in the manager'...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Issuer ticker symbol — or a CIK (SEC identifier). |
| `lookback_days` | integer | no | default `90` | Lookback window for insider + blockholder components. Default 90. |
| `weight_institutional` | number | no | — | Your own weight for the institutional component (0–1). Omit for the standard blend. |
| `weight_blockholder` | number | no | — | Your own weight for the blockholder component (0–1). Omit for the standard blend. |
| `weight_insider` | number | no | — | Your own weight for the insider component (0–1). Omit for the standard blend. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD) applied to all three legs (institutional, insider, blockholder) via SEC accepted_at — filings accepted after this date are excluded so the composite is computed with zero look-ahead. Omit for the latest knowable signal. |

**Output fields:** `ticker`, `cik`, `company_name`, `period_end`, `as_of_date`, `composite_score`, `insider_component`, `institutional_component`, `blockholder_component`, `weights`, `components`, `coverage`, `metrics_display`

### `get_ownership_pack`

**Ownership Pack** · min plan `full` · read-only · paging: none

Who owns a company and who is moving, in one call, already cited: top holders (13F, insiders, 13D/13G), recent insider transactions and sentiment, blockholders with 13G to 13D flips (`going_active`), and the smart-money flow. Each section is the underlying tool's output unchan...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Company ticker or CIK (SEC identifier), e.g. 'AAPL' or '0000320193'. A CIK is the stable identifier. |
| `lookback_days` | integer | no | default `180` | Window for insider transactions and flow. Default 180. Ignored for insiders when `as_of_date` is set. |
| `as_of_date` | string | no | — | Point-in-time cutoff: every section reads only what the SEC had accepted by this date. A section that cannot honour it is not run and says so. |

**Output fields:** `pack`, `company`, `as_of_date`, `degraded`, `note`, `sections`

### `restore_deleted`

**Restore a Deleted Item** · min plan `sp500` · writes · paging: none

Restore a deleted record to the state it held before the delete: a watchlist, Signal, report, rule, citation correction, uploaded document, memory note, dismissed inbox item, cancelled scheduled task or agent. Key args: `kind` (each kind's limits are on the argument) and `id`....

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `kind` | enum | yes | one of `watchlist`, `signal`, `report`, `rule`, `citation_override`, `uploaded_document`, `agent_memory`, `inbox_item`, `scheduled_task`, `agent` | Which record type to restore. Each comes back as it was before the delete, with these limits. signal: a paused one comes back paused. report: its prior status and visibility (private when that was not recorded). rule: resumes evaluating; refused when the Signal cap is full. citation_override: a person's correction, restored only by that person's Undo click in the Workspace, until a new save for the same fact replaces it. uploaded_document: only within its 24-hour life while its file exists. agent_memory: refused (`key_taken`) if the key was written again since. scheduled_task: only while its wake time is ahead and the cap has room; completed and owner-inactive tasks are not restorable. agent: back enabled or paused; a scheduled time missed while deleted moves to the next one, so restoring never starts a run; refused (`id_taken`) if a live agent holds the id. |
| `id` | string | yes | — | The record's id. For a watchlist this is the `watchlist_id` returned by `delete_watchlist` — NOT its name, because deleting a watchlist frees its name for reuse. For a rule, the `rule_id`; for a citation override, its `fact_id`; for an uploaded document, its `upload_id`; for agent_memory the memory key (up to 128 chars); for inbox_item the `inbox_id`; for scheduled_task the `task_id`; for agent the `agent_id`. |

**Output fields:** `kind`, `id`, `status`, `prior_status_known`

### `undo_change`

**Undo a Change** · min plan `sp500` · writes · paging: none

Put a record back as it was before one write. Pass the `change_id` from the `undo` handle of `update_signal`, `update_report`, `mark_inbox_read` or `stage_action` (withdraws a pending proposal; its tool never runs). A report comes back as a new head version, history kept. Refu...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `change_id` | string | yes | — | The `undo.args.change_id` a reversible write returned. A client cannot supply any other state. |

**Output fields:** `undone`, `kind`, `ids`, `undo`

### `run_workflow`

**Run Saved Workflow** · min plan `sp500` · read-only · paging: none

Returns the plan of a saved workflow for one ticker (or up to 50 with `tickers`); it does not run the steps. Run each `plan` entry yourself, in order: call the named tool or SOP with its `args`, and skip a step when its `skip_if` matches the previous step's output (`path` equa...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `workflow_id` | string | yes | — | Workflow id from the user's Valuein Workspace (valuein.biz/workspace/workflows); ask the user for it. |
| `ticker` | string | no | — | US-listed ticker the workflow should run against, e.g. 'AAPL'. Pass either `ticker` (single) or `tickers` (batch up to 50). Exactly one is required. |
| `tickers` | array | no | — | Batch mode: up to 50 US-listed tickers, e.g. a watchlist's. The response then has `plans` (one plan per ticker) instead of `plan`. |

**Output fields:** `meta`, `workflow`, `ticker`, `plan`, `plans`, `instructions`

### `list_citation_overrides`

**List Citation Overrides** · min plan `sp500` · read-only · paging: cursor

Corrections a person made to cited values in your reports, newest first. Use it with `ticker` to respect those corrections when you regenerate a report; corrections are made only by a person in the Workspace. Key args: `ticker`, `fact_id` (at most one row), `limit` (up to 100,...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | no | — | Optional ticker filter, case-insensitive. Uppercased internally. |
| `fact_id` | string | no | — | Optional fact_id filter — returns at most one row. |
| `limit` | integer | no | default `20` | Maximum number of citation overrides to return (1–100). Defaults to 20. |
| `cursor` | integer | no | — | Cursor from the previous response's `next_cursor` — the updated_at of the last row on that page. Omit for first page. |

**Output fields:** `overrides`, `next_cursor`, `total_count`

### `list_figure_reviews`

**List Figure Reviews** · min plan `sp500` · read-only · paging: none

The review marks a person has recorded on the figures of one of your reports, with a count per state. Use it to see which figures still need a person; marks are made only by a person in the Workspace. Key args: `report_id`. Returns `reviews` (with each mark's frozen figure and...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Identifier of the report to list figure reviews for. |

**Output fields:** `report_id`, `reviews`, `summary`, `cleared`

### `get_research_file`

**Get Auditable Research File** · min plan `sp500` · read-only · paging: none

The audit trail behind one of your own agent runs: the prompt, every tool call in order, every cited `fact_id`, every human approval and the models used, read from the ledger written as the run ran. Pass exactly one of `report_id` (richer: adds `human_review` and `sources`) or...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | no | — | Report identifier — from create_report, list_my_reports or search_reports. Resolves the run behind that report and adds the human_review + sources sections. Pass this OR run_id, not both. |
| `run_id` | string | no | — | Run identifier, as returned by list_agent_runs. Pass this OR report_id, not both. |
| `format` | enum | no | one of `json`, `pdf`, `xlsx`; default `json` | json (default) = the assembled file inline. pdf = a presigned download URL for the branded compliance PDF — the human-facing artifact; rendered fresh on every call, never cached. xlsx = the figure register (with document `figure_register`). |
| `document` | enum | no | one of `figures`, `audit_file`, `start_here`, `certificate`, `annotated_report`, `figure_register` | A report's evidence document (needs report_id), all drawn from one set of figure records. `figures` (format json): every figure with its F-id, kind (filed, computed, found, judgment, exception), receipt id, verify link and SEC source. `audit_file`, `certificate`, `annotated_report`, `start_here` (format pdf). `figure_register` (format xlsx). Omit it for the run's research file. |

**Output fields:** `found`, `run_id`, `file`, `figures`, `counts`, `url`, `filename`, `content_type`, `size_bytes`, `expires_in_seconds`, `expires_at`

### `verify_report_figures`

**Verify Report Figures** · min plan `sp500` · read-only · paging: none

Which verifier: one fact_id → verify_fact_lineage; a list of fact_ids or derived_ids → verify_facts; a number with no id → match_derived; a number quoted from filing text or insider/13F/13D/G rows → verify_filing_figures; every number in a saved report → verify_report_figures;...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Identifier of the report to verify, as returned by create_report / list_my_reports / save_freeform_report. Must be authored by the calling customer. |

**Output fields:** `report_id`, `version`, `figures`, `coverage`, `summary`, `lineage`, `fixes`, `statements`, `quotes`

### `save_watchlist`

**Save Watchlist** · min plan `sp500` · writes · paging: none

Create, change or replace a named watchlist of tickers or CIKs. To CHANGE a list pass `add` and/or `remove`: they apply to the list as it is when the write runs. Pass `tickers`, the whole list, only to create a list or to replace it on purpose. `changes` names what was added a...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `name` | string | yes | — | The list's name, unique per user without regard to case. |
| `tickers` | array | no | — | The whole list (up to 500), to create a list or replace it on purpose: every company not named here is removed. To add or remove companies, use `add` / `remove` instead (not both). Normalised to uppercase, deduped. |
| `add` | array | no | — | Companies to add to the list as it is when the write runs (a write approved later never undoes a change made in between); a missing list is created with them. One already in the list is reported in `changes.already_in_list`. Not with `tickers`. |
| `remove` | array | no | — | Companies to remove from the list as it is when the write runs. One not in the list is a no-op, reported in `changes.not_in_list`. Not with `tickers`; not a company also in `add`. |
| `criteria` | string\|null | no | — | Optional free-form screening criteria description. With `tickers`, null or omitted means no criteria (an edit's `prior.criteria` of null is saved back as-is to undo it). With `add` / `remove`, omit it to keep the list's criteria; null clears them. |
| `weights` | object\|null | no | — | Optional relative position weights, ticker → number (e.g. {"AAPL": 40, "MSFT": 60}). They need NOT sum to 1 or 100 — normalisation is a display decision. Any ticker not in the saved list is dropped. Omit to leave existing weights untouched; pass null to clear them. With `tickers` the map replaces the stored one; with `add` / `remove` it sets the weights of the tickers it names and keeps the rest. |

**Output fields:** `watchlist`, `created`, `prior`, `changes`

### `list_watchlists`

**List Watchlists** · min plan `sp500` · read-only · paging: cursor

Your watchlists, newest first: `id`, `name`, `tickers`, `status` and counts. Use it to find a list; `get_watchlist` reads one list, `watchlist_diff` finds new filings across lists. Key args: `status` (`active` by default, `archived`, `all`), `limit` (up to 100, default 20), `c...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `status` | enum | no | one of `active`, `archived`, `all`; default `active` | Filter by state; defaults to `active`. Use `all` to include archived watchlists. |
| `limit` | integer | no | default `20` | Maximum number of watchlists to return (1–100). Defaults to 20. |
| `cursor` | string | no | — | Opaque pagination cursor from a previous response; omit for the first page. |

**Output fields:** `watchlists`, `next_cursor`, `total_count`

### `get_watchlist`

**Get Watchlist** · min plan `sp500` · read-only · paging: none

One of your watchlists by `name` (case-insensitive; not an id): its full ticker set, criteria and weights. An unknown name returns `NOT_FOUND`. For new filings across it use `watchlist_diff`. Plan: Benchmark and above.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `name` | string | yes | — | Watchlist name to fetch (case-insensitive, 1–80 chars). |

**Output fields:** `watchlist`

### `delete_watchlist`

**Archive Watchlist** · min plan `sp500` · destructive · paging: none

Delete one of your watchlists by `name` (not id); the name is free to reuse at once. It stays readable with `list_watchlists` `status: archived`. Returns `watchlist_id`: pass it, not the name, to `restore_deleted` (kind `watchlist`) to undo. Repeating the call is harmless. Pla...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `name` | string | yes | — | Watchlist name to soft-delete (case-insensitive, 1–80 chars); frees the name for reuse. |

**Output fields:** `watchlist_id`, `status`

### `set_agent_memory`

**Set Agent Memory** · min plan `sp500` · writes · paging: none

Save one note for this user under a `key` so it carries across sessions: preferences, prior conclusions, working context. Reusing a key replaces its value and returns the old one in `prior_value`. Never store a figure you would cite: figures come from the data tools with their...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `key` | string | yes | — | Memory key (1–128 chars). Reusing an existing key overwrites its value. |
| `value` | string | yes | — | The note to remember (≤8000 chars). Never store a figure you would cite as a fact — those come from data tools. |

**Output fields:** `memory`, `created`, `prior_value`

### `get_agent_memory`

**Get Agent Memory** · min plan `sp500` · read-only · paging: none

Your saved notes for this user, newest first: preferences, prior conclusions and working context kept across sessions. Use it at the start of a task to re-ground yourself; omit `key` for every note, or pass one `key`. Returns `memories`; an absent key returns an empty list, no...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `key` | string\|null | no | — | A specific key to fetch, or omit/null to recall all memory (newest-first). |

**Output fields:** `memories`

### `delete_agent_memory`

**Delete Agent Memory** · min plan `sp500` · destructive · paging: none

Delete one of your notes for this user by `key` when it is wrong, superseded or was scratch: every note is read back at the start of later runs. Returns `deleted` (false when the key was already absent, not an error); it also frees a slot under the 200-note cap. Undo with `res...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `key` | string | yes | — | The memory key to forget. Discover keys with get_agent_memory (no key = list all). |

**Output fields:** `key`, `deleted`

### `watchlist_diff`

**Watchlist Diff** · min plan `sp500` · read-only · paging: none

New SEC filings across a set of companies since a date. Name them with exactly one of `name` (a saved watchlist), `names` (several) or `tickers` (an ad-hoc list: do not save a watchlist just to ask). Filing metadata only. Up to 50 companies per call (`truncated` when more); a ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `name` | string | no | — | Name of a watchlist the caller has already saved. Pass exactly one of `name`, `names`, `tickers`. |
| `names` | array | no | — | Names of saved watchlists to scan together; their companies are de-duplicated. A name that is not found is skipped and listed in `watchlists_not_found`. Pass exactly one of `name`, `names`, `tickers`. |
| `tickers` | array | no | — | Tickers or CIKs to scan, passed directly. Use this for an ad-hoc question — do NOT create a watchlist in order to ask one, since that writes a durable record into the user's account. Pass exactly one of `name`, `names`, `tickers`. |
| `since` | string | yes | — | Cutoff date (YYYY-MM-DD); the diff returns SEC filings whose filing_date is on or after this date. |
| `form_types` | array | no | — | EDGAR form codes to include (any form: 10-K, 8-K, 20-F, 6-K, S-1, ...). Defaults to 10-K + 10-Q + 8-K. |

**Output fields:** `watchlist_name`, `watchlists_not_found`, `since`, `tickers_scanned`, `tickers_requested`, `truncated`, `tickers_failed`, `filings`

### `create_signal`

**Create Signal** · min plan `sp500` · writes · paging: none

Signals alert a person when a data condition holds; for a trigger → action automation use the `*_rule` tools. Conditions: `filing_event`, `ratio_threshold`, `watchlist_change`, `fundamental_change`, `watchlist_restatement` (a company you follow restates a figure, amends a repo...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `name` | string | yes | — | Human-readable label. |
| `condition` | object | yes | — | What to watch, checked every few minutes: `filing_event` (a company files a chosen form), `ratio_threshold` (a ratio crosses a level), `watchlist_change` (any company on a watchlist files), `fundamental_change` (Pro and above: one concept reports a new period or is restated) or `watchlist_restatement` (Pro and above: a company you follow, or on one watchlist, changes a figure it already filed, amends a report or files an 8-K Item 4.02; fires when the filing arrives). Insider forms (3, 4, 5, 144), 13F-HR, SC 13D, SC 13G and an empty `forms` list (every form) need Institutional; other plans get `ENTITLEMENT_DENIED` with an upgrade link. |
| `channel` | object | no | — | One delivery channel for a match: `email` (filing conditions: every filing matched since the last digest, each with its SEC link, in one email at the person's local 7am; other conditions: at most one email per Signal per UTC day, the rest go to the inbox), `webhook` (HMAC-SHA256-signed POST to your URL), `slack` (POST to a hooks.slack.com incoming-webhook URL), `dashboard` (the in-app inbox, read with `list_signal_inbox`) or `agent_run` (runs one of your agents by its id and delivers the result to your inbox; the run is billed to your own AI key or balance). On Benchmark, filing alerts on every channel are held to one release a day at 20:00 New York time. Use `channels` to deliver to several; one of the two is required. |
| `channels` | array | no | — | Several delivery channels for a match, in order (up to 4, each a distinct type and target), e.g. `[{type:'dashboard'},{type:'email',target:'you@fund.com'}]` for the inbox item and the email. The first entry is what `channel` reports. Wins over `channel` when both are given. |
| `replaces_signal_id` | string | no | — | Optional: the id of a Signal this call replaces with a new one. Prefer `update_signal`, which edits in place and keeps the fire history; use this only when you want a fresh record. A live Signal you own is not counted against the cap, so the swap takes no extra slot; an unknown, deleted or foreign id is ignored and the cap applies normally. |

**Output fields:** `signal`, `cron_indexed`

### `update_signal`

**Update Signal** · min plan `sp500` · writes · paging: none

Edit one of your Signals in place (name, condition or channels), keeping its id, fire history and past deliveries; `create_signal` makes a new one. Key args: `alert_id`, then only the fields to change (`channels` replaces the whole list). A deleted Signal is refused: `restore_...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `alert_id` | string | yes | — | The signal's `id` from `list_signals` / `create_signal`. |
| `name` | string | no | — | New human-readable label. |
| `condition` | object | no | — | New condition, the same shapes `create_signal` takes, with the same plan rules (`fundamental_change` and `watchlist_restatement` need Pro). Replaces the stored condition entirely. |
| `channels` | array | no | — | New delivery list (up to 4, each a distinct type and target). Replaces the stored list entirely; the first entry becomes `channel`. A webhook entry that keeps its URL and omits `hmac_secret` keeps the stored secret. |

**Output fields:** `signal`, `cron_indexed`, `undo`

### `list_signals`

**List Signals** · min plan `sp500` · read-only · paging: cursor

Signals alert a person when a data condition holds; for a trigger → action automation use the `*_rule` tools. Lists your Signals, newest first: `id`, `condition`, `channels`, `status`, `trigger_count` and evaluator health (`last_error_message`). Key args: `status` (`active` by...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `status` | enum | no | one of `active`, `paused`, `deleted`, `all`; default `active` | Filter by lifecycle state; defaults to `active`. Use `all` to include paused and soft-deleted signals. |
| `limit` | integer | no | default `20` | Maximum number of signals to return (1–100). Defaults to 20. |
| `cursor` | string | no | — | Opaque pagination cursor from a previous response; omit for the first page. |

**Output fields:** `signals`, `next_cursor`, `total_count`

### `delete_signal`

**Delete Signal** · min plan `sp500` · destructive · paging: none

Signals alert a person when a data condition holds; for a trigger → action automation use the `*_rule` tools. Delete one of your Signals by `signal_id`: it stops firing at once. To change a Signal use `update_signal`, which keeps its id and history. Undo with `restore_deleted`...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `signal_id` | string | yes | — | Identifier of the signal to soft-delete, as returned by create_signal or list_signals. |

**Output fields:** `signal_id`, `status`

### `test_signal`

**Test Signal (synthetic fire)** · min plan `sp500` · writes · paging: none

Signals alert a person when a data condition holds; for a trigger → action automation use the `*_rule` tools. Sends a test alert through every channel of one Signal, to check that an email address, webhook or Slack hook works; use it right after `create_signal`. It is marked `...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `signal_id` | string | yes | — | Identifier of the signal to fire a synthetic test notification through, as returned by create_signal or list_signals. |

**Output fields:** `signal_id`, `outcome`, `channel_type`, `status_code`, `error_message`, `channel_results`

### `list_signal_inbox`

**List Signal Inbox** · min plan `sp500` · read-only · paging: cursor

Your in-app inbox, newest first: Signal alerts sent to the `dashboard` channel (and `test_signal` fires) plus notices such as finished or skipped agent runs and morning briefs. Use it to see what fired; for the Signal definitions use `list_signals`. Key args: `unread_only`, `i...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `unread_only` | boolean | no | default `false` | When true, return only unread items. |
| `include_dismissed` | boolean | no | default `false` | When true, also return items the caller previously dismissed. |
| `limit` | integer | no | default `20` | Maximum number of inbox items to return (1–100). Defaults to 20. |
| `cursor` | integer | no | — | Pagination cursor — the `fired_at` of the last item on the previous page. |

**Output fields:** `items`, `next_cursor`, `unread_count`

### `mark_inbox_read`

**Mark Inbox Item Read** · min plan `sp500` · writes · paging: none

Mark one inbox item read by its `inbox_id` (from `list_signal_inbox`; not a Signal id). Marking it again keeps the first read time. Returns `unread_count`, and `undo` when it marked an unread item (`undo_change` makes it unread again); an already-read item returns `undo: null`...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `inbox_id` | string | yes | — | Identifier of the inbox item to mark read, as returned by list_signal_inbox or the signals feed resource. |

**Output fields:** `inbox_id`, `marked_read`, `unread_count`, `undo`

### `dismiss_inbox_item`

**Dismiss Inbox Item** · min plan `sp500` · destructive · paging: none

Hide one inbox item by its `inbox_id` (from `list_signal_inbox`; not a Signal id). It stays readable with `include_dismissed: true`; repeating the call is harmless. Returns `unread_count`. Undo with `restore_deleted` (kind `inbox_item`). Plan: Benchmark and above.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `inbox_id` | string | yes | — | Identifier of the inbox item to dismiss (soft-delete), as returned by list_signal_inbox. |

**Output fields:** `inbox_id`, `dismissed`, `unread_count`

### `stage_action`

**Stage Action** · min plan `sp500` · writes · paging: none

Propose a write for a person to approve; nothing runs. Use it instead of the write itself when you act with no person watching (a scheduled agent, an unattended run) and the write is risky. A read tool returns `not_required`: call it directly. Returns `staged_action_id` and an...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `tool_name` | string | yes | — | The tool this action would call once a person approves it (e.g. `create_signal`, `publish_report`). Its own risk hints decide: a read-only tool is never staged (`result: not_required`, call it directly); a write is staged. A sign-off, review mark or citation correction is refused. |
| `tool_args` | object | no | default `{}` | The exact arguments to replay through that tool if a person approves. |
| `origin` | string | yes | — | Free-form label naming who proposes this action, e.g. 'claude-connector', 'cursor' or 'my-research-bot', so the person can tell which session or agent proposed it. |

**Output fields:** `result`, `risk_tier`, `staged_action_id`, `staged_action`, `undo`

### `list_pending_approvals`

**List Pending Approvals** · min plan `sp500` · read-only · paging: cursor

Your staged actions still waiting for a person's decision (status `proposed`), newest first. Use it to see what an unattended run has queued; a person approves or rejects each one in the Workspace. Key args: `limit` (up to 100, default 25), `cursor`. Returns `staged_actions`, ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `limit` | integer | no | default `25` | Page size (max 100). |
| `cursor` | string | no | — | Pagination cursor from a previous page's next_cursor. |

**Output fields:** `staged_actions`, `next_cursor`, `total_count`

### `schedule_task`

**Schedule Task** · min plan `sp500` · writes · paging: none

Set a follow-up for later ("re-check AAPL margins in 30 days") for up to 90 days ahead. When it is due an inbox item lands for the owner. Use it when you decide mid-task that something is worth re-checking; for recurring work use an agent with a schedule (`save_agent`). With `...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `task` | string | yes | — | What to re-check, in plain words; it is the inbox item's text when the task is due. |
| `wake_in_days` | number | yes | — | How many days from now this task becomes due (0 &lt; n &lt;= 90). |
| `context` | object | no | — | State needed to rebuild a fresh prompt when the task is due (report ids, notes). Set `managed: true` and `team_id: "<agent id>"` to also start a billed run of that agent when due, grounded in this context; if the run cannot be started then, only the inbox item lands, so report the outcome you see. |

**Output fields:** `task_id`, `wake_at`, `status`

### `list_scheduled_tasks`

**List Scheduled Tasks** · min plan `sp500` · read-only · paging: cursor

Your scheduled follow-ups (from `schedule_task`), newest first: what is queued and what already woke. Key args: `status` (`pending` by default, `completed`, `cancelled`, `cancelled_owner_inactive`, `all`), `limit` (up to 100, default 20), `cursor`. Returns `tasks`, `next_curso...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `status` | enum | no | one of `pending`, `completed`, `cancelled`, `cancelled_owner_inactive`, `all`; default `pending` | Filter by lifecycle state; defaults to `pending`. |
| `limit` | integer | no | default `20` | Tasks per page, 1 to 100; defaults to 20. |
| `cursor` | integer | no | — | Pagination cursor from a previous response's next_cursor. |

**Output fields:** `tasks`, `next_cursor`

### `cancel_scheduled_task`

**Cancel Scheduled Task** · min plan `sp500` · destructive · paging: none

Cancel one of your pending scheduled tasks by `task_id`. Only a `pending` task can be cancelled; `cancelled` is false when it already woke, was cancelled or is not found. Undo with `restore_deleted` (kind `scheduled_task`) while its wake time is still ahead and the cap has roo...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `task_id` | string | yes | — | Identifier of the scheduled task to cancel. |

**Output fields:** `task_id`, `cancelled`

### `create_rule`

**Create Rule** · min plan `sp500` · writes · paging: none

Rules automate: a trigger starts an action (run an agent, write a report, post to the inbox, schedule a task, send an alert); to alert a person use create_signal. An optional single comparison filters the trigger payload; read the returned trigger_wiring_status and dry-run wit...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `name` | string | yes | — | Human-readable label. |
| `trigger` | object | yes | — | Which live event fires this rule. A `filing_event` rule fires within minutes of a filing on Pro and Institutional; on Benchmark it fires once a day at 20:00 New York time for filings detected by then, with no inbox item, webhook, Slack message or agent run before it. |
| `condition_expr` | string | no | — | Optional single comparison on the trigger payload, "field op value" with op one of gt, gte, lt, lte, eq (e.g. "ratio_value gt 5"). Omit to fire on the trigger alone. No AND, OR or loops, by design (it also guards against rule loops): compose several rules instead. |
| `action` | object | yes | — | What happens when the rule fires: run_team, send_alert, create_report, schedule_task or post_inbox. `score_thesis` is retired and refused. |
| `replaces_rule_id` | string | no | — | Optional: the id of the rule this call replaces, when saving an edit (rules have no update tool, so an edit is a create, then `delete_rule` on the old one). A live rule you own is not counted against the cap, so the edit takes no extra slot; an unknown, deleted or foreign id is ignored and the cap applies normally. |

**Output fields:** `rule`, `warning`

### `list_rules`

**List Rules** · min plan `sp500` · read-only · paging: cursor

Rules automate: a trigger starts an action; to alert a person when a data condition holds use the `*_signal` tools. Lists your rules, newest first, each with its `trigger_wiring_status`. Key args: `limit` (up to 100, default 20), `cursor`. Returns `rules`, `next_cursor`. Plan:...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `limit` | integer | no | default `20` | Rules per page, 1 to 100; defaults to 20. |
| `cursor` | integer | no | — | Pagination cursor from a previous response's next_cursor. |

**Output fields:** `rules`, `next_cursor`

### `delete_rule`

**Delete Rule** · min plan `sp500` · destructive · paging: none

Rules automate: a trigger starts an action; to alert a person when a data condition holds use the `*_signal` tools. Delete one of your rules by `rule_id`: it stops firing at once. To change a rule, call `create_rule` with `replaces_rule_id` set to this id, then delete this one...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `rule_id` | string | yes | — | Identifier of the rule to delete, from `create_rule` or `list_rules`. Deleting it again is harmless. |

**Output fields:** `rule_id`, `status`

### `test_rule`

**Test Rule (dry run)** · min plan `sp500` · read-only · paging: none

Rules automate: a trigger starts an action; to alert a person when a data condition holds use the `*_signal` tools. Dry-runs one rule's `condition_expr` against a sample trigger payload and says whether it would fire; it never runs the action. Use it right after `create_rule`....

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `rule_id` | string | yes | — | Identifier of the rule to dry-run, from create_rule or list_rules. |
| `sample_payload_override` | object | no | — | Field values merged over the built-in sample payload for this rule's trigger type, e.g. `{ form_type: "10-K" }` for a `filing_event` rule or `{ ratio_value: 7 }` for an `alert_fired` rule. |

**Output fields:** `rule_id`, `would_fire`, `reason`, `synthetic_payload`, `action_type`, `note`

### `get_morning_brief`

**Get Morning Brief** · min plan `sp500` · read-only · paging: none

Read the caller's morning brief: what changed overnight across their watchlists, as the Workspace wrote it. Omit `day` for the newest brief, or pass `day` (YYYY-MM-DD). Returns `found`, `day`, `status`, `body_markdown`. `found: false` means none exists yet, which is normal. Pl...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `day` | string | no | — | Specific day to fetch (YYYY-MM-DD). Omit to get the most recent brief available for this customer. |

**Output fields:** `found`, `day`, `status`, `body_markdown`, `model`, `provider`, `created_at`

### `list_agent_runs`

**List Agent Runs** · min plan `sp500` · read-only · paging: none

Your agent runs, newest first, whatever started them: `run_agent`, a schedule, a rule, a `schedule_task` wake or the Workspace. Use it to check on runs; for one run's full detail use `get_agent_run`. Key args: `status` (exact match, e.g. `completed`, `failed`, `running`), `age...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `limit` | integer | no | — | Max runs to return (1-50, default 10). |
| `status` | string | no | — | Filter to an exact status match. |
| `agent_id` | string | no | — | Filter to runs belonging to one agent (from save_agent/list_agents). |

**Output fields:** `runs`

### `get_agent_run`

**Get Agent Run** · min plan `sp500` · read-only · paging: none

Full detail of one of your agent runs: status, goal, tickers, cost, artifact ids, role breakdown and any error. Use it after `run_agent` or `list_agent_runs`; it reads runs started anywhere, the Workspace included. Key args: `run_id`. Returns `found` and `run` (`status`, `arti...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `run_id` | string | yes | — | Run identifier, from list_agent_runs. |

**Output fields:** `found`, `run`

### `save_agent`

**Save Agent** · min plan `sp500` · writes · paging: none

Create or update one of your agents: a saved goal, companies and trigger. Omit `agent_id` to create; pass it to update. `agent_type` is fixed at creation: `workflow` runs a fixed list of `steps` (free), `autonomous` is AI-directed and billed to your own AI key first, then your...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `agent_id` | string | no | — | Omit to create a new agent; pass an existing agent's id (from save_agent/list_agents/get_agent) to update it. |
| `name` | string | yes | — | Human-readable label. |
| `goal` | string | yes | — | What this agent is trying to accomplish: it directs an autonomous agent and documents a workflow agent's steps. |
| `tickers` | array | yes | — | US tickers this agent operates over. Normalised to uppercase. |
| `agent_type` | enum | yes | one of `workflow`, `autonomous` | Required on every call and fixed at creation: an update with a different type is refused (delete and recreate the agent to change it). "workflow" runs a fixed list of `steps`, free. "autonomous" is AI-directed and billed to your own AI key first, then your balance. |
| `when` | enum | yes | one of `manual`, `schedule` | "manual" runs only through `run_agent` or the Workspace; "schedule" runs on the `schedule` object (weekly needs `day_of_week`, monthly `day_of_month`). |
| `schedule` | object | no | — | Required when when="schedule"; ignored otherwise. |
| `managed_model` | string | no | — | Accepted for compatibility and ignored; omit it. Runs on your Valuein balance use Valuein's one model, and runs on your own AI key use that key's model. Only valid for `autonomous`. |
| `steps` | array | no | — | The fixed steps of a `workflow` agent, each `{ kind: "tool" \| "sop", name, args, label? }`. Required and non-empty when creating a workflow agent; omit it for an `autonomous` agent. |

**Output fields:** `agent`, `created`

### `list_agents`

**List Agents** · min plan `sp500` · read-only · paging: none

Your agents: `id`, `name`, `goal`, `tickers`, `agent_type`, trigger, schedule, enabled state and last and next run. Use it to find an agent; for one agent's detail use `get_agent`, for its runs `list_agent_runs`, to start one now `run_agent`. Key args: `agent_type` (`workflow`...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `limit` | integer | no | default `20` | Max agents to return (1-50, default 20). |
| `agent_type` | enum | no | one of `workflow`, `autonomous` | Filter to one agent_type. |

**Output fields:** `agents`

### `get_agent`

**Get Agent** · min plan `sp500` · read-only · paging: none

Full detail of one of your agents by `agent_id` (from `list_agents` or `save_agent`). Use it before changing the agent with `save_agent`. Returns `found` and `agent`. `found: false` means the id is unknown or not yours; the two are never told apart. Plan: Benchmark and above.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `agent_id` | string | yes | — | Agent identifier, from save_agent or list_agents. |

**Output fields:** `found`, `agent`

### `delete_agent`

**Delete Agent** · min plan `sp500` · destructive · paging: none

Delete one of your agents by `agent_id`. A built-in system agent (`is_system: true`) is refused; an unknown or already-deleted id returns `NOT_FOUND`. Undo with `restore_deleted` (kind `agent`): it comes back enabled or paused, as it was. Plan: Benchmark and above.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `agent_id` | string | yes | — | Identifier of the agent to delete, from `list_agents` or `get_agent`. |

**Output fields:** `agent_id`, `status`

### `run_agent`

**Run Agent** · min plan `sp500` · writes · paging: none

Start one of your own agents now, outside its schedule. An `autonomous` agent's run is billed to your own AI key first, then your balance; a `workflow` run is free. A run that cannot start (no funded AI, an inactive account, no steps or no companies) returns an error that says...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `agent_id` | string | yes | — | Identifier of the agent to run now, from `list_agents` or `save_agent`. |

**Output fields:** `run_id`, `recipe_id`

### `create_report`

**Create Research Report** · min plan `sp500` · writes · paging: none

Creates and saves a reverse-DCF report: the stage-1 free-cash-flow growth a share price implies, with a 5×5 WACC × terminal-growth grid and every figure cited to its SEC filing. Use it to save a reverse DCF; for a forward DCF use `compute_dcf`, to save your own writing use `sa...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_type` | enum | yes | one of `reverse_dcf` | Subtype. Only `reverse_dcf` is created now (requires ticker + params); thesis reports were retired in 3.14.0 and stored ones still read. |
| `ticker` | string | no | — | US-listed ticker — required for report_type=reverse_dcf. Case-insensitive. |
| `params` | object | no | — | Reverse-DCF parameters — required for report_type=reverse_dcf. |
| `title` | string | no | — | Optional human-supplied title; auto-generated when omitted. |
| `idempotency_key` | string | no | — | Optional key for at-most-once semantics. Same key from the same user always yields the same report id. |

**Output fields:** `report`, `sections`, `citations`, `structured`, `markdown`

### `get_report`

**Get Research Report** · min plan `sp500` · read-only · paging: none

Returns the current version of one report: its markdown, its full structured payload or a preview. Use it to read a report; for an archived version use `get_report_version`, to find published reports use `search_reports`. Key args: `report_id`, `format` (`markdown` by default;...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Id from `create_report` or `list_my_reports`. |
| `format` | enum | no | one of `markdown`, `json`, `preview`; default `markdown` | `markdown` (default): the rendered body. `json`: sections with `block_ids`, citations and the report type's structured data. `preview`: title and abstract only; a guest who is not the author always gets the preview. |

**Output fields:** `report`, `format`, `markdown`, `sections`, `citations`, `structured`

### `check_report_figures_current`

**Check Report Figures Are Current** · min plan `sp500` · read-only · paging: none

Which verifier: one fact_id → verify_fact_lineage; a list of fact_ids or derived_ids → verify_facts; a number with no id → match_derived; a number quoted from filing text or insider/13F/13D/G rows → verify_filing_figures; every number in a saved report → verify_report_figures;...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Id from `create_report` or `list_my_reports`: your own report, or a published one your plan can read. |
| `since` | string | no | — | A date (YYYY-MM-DD): a figure counts as revised only by a filing made after this day, instead of after the report's sign-off or last save. The whole of this day counts as already known. |
| `include_cause` | boolean | no | default `false` | Also read why each figure was revised, from the revising filing: adds `cause` (error, merger, reclass or none), `cause_quote` and `cause_state`, one filing read per revised figure. Default false. |

**Output fields:** `report_id`, `basis`, `checked`, `degraded`, `revised`

### `list_my_reports`

**List My Research Reports** · min plan `sp500` · read-only · paging: cursor

Lists your own reports, newest first. Use it to find a report id; to search reports others published use `search_reports`. Key args: `status` (default `ready`; pass `draft` or `all` to see drafts), `report_type`, `ticker`, `limit` (up to 100), `cursor` (the previous `next_curs...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `status` | enum | no | one of `draft`, `ready`, `listed`, `delisted`, `all`; default `ready` | Filter by status. Default 'ready' (excludes drafts + delisted). |
| `report_type` | enum | no | one of `reverse_dcf` | Filter by report type. |
| `ticker` | string | no | — | Filter to a single ticker (case-insensitive). |
| `limit` | integer | no | default `20` | Page size. |
| `cursor` | string | no | — | Cursor from previous `next_cursor`. |

**Output fields:** `reports`, `next_cursor`

### `delete_report`

**Delete (Soft) Research Report** · min plan `sp500` · destructive · paging: none

Deletes one of your own reports: it leaves the catalog, turns private and is kept 90 days, so `restore_deleted` can bring it back. Use it to remove a report; to stop sharing it but keep it use `unpublish_report`. Key args: `report_id`. Returns: `report_id`, `status: "delisted"...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Id from `create_report` or `list_my_reports`. |

**Output fields:** `report_id`, `status`

### `publish_report`

**Publish Report (free)** · min plan `sp500` · writes · paging: none

Publish one of your own reports (free). A person approves this in the Workspace when it is staged. `listed` puts it in `search_reports`; `unlisted` makes it readable only by its link. Run `verify_report_figures` first: a figure the filing contradicts that no person has reviewe...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Id of one of your reports, from `create_report`, `save_freeform_report` or `list_my_reports`. Fix each `differs` from `verify_report_figures` first: quote the filing's own `display` with `update_report`, or ask the person to review it in the Workspace (a review mark is a person's click, never a tool call). Each share price the author supplied in the report needs its date, and at most 25 such prices are allowed. |
| `visibility` | enum | no | one of `unlisted`, `listed`; default `listed` | `listed`: found by `search_reports`. `unlisted`: readable only by its link. Default `listed`. |
| `price_cents` | integer | no | — | Omit, or pass 0: every listing is free, and any other value is refused. |
| `tier_required` | enum | no | one of `sample`, `sp500`, `pro`, `full`, `enterprise` | The lowest plan that reads the full body, no higher than your own. Defaults to your plan. |

**Output fields:** `report`

### `unpublish_report`

**Unpublish Report (back to private)** · min plan `sp500` · destructive · paging: none

Takes one of your published reports back to private: out of the catalog, and its link stops working for others. Use it to stop sharing a report; to remove it use `delete_report`. Key args: `report_id`. Returns: `report`. Unpublishing twice succeeds. Plan: Benchmark and above.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Id of your published report, from `list_my_reports`. |

**Output fields:** `report`

### `search_reports`

**Search Published Reports** · min plan `sample` · read-only · paging: cursor

Searches published research reports by keyword over title and abstract. Use it to find reports others published; for your own use `list_my_reports`, to read one use `get_report`. Key args: `query`, `ticker`, `report_type`, `sort` (`newest` by default, or `oldest`), `limit`, `c...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `query` | string | no | — | Free-text query over title + abstract (case-insensitive). |
| `ticker` | string | no | — | Filter to a single subject ticker. |
| `report_type` | enum | no | one of `reverse_dcf` | Filter by report type. |
| `price_max_cents` | integer | no | — | Ignored: every listing is free. |
| `sort` | enum | no | one of `newest`, `oldest`; default `newest` | Order by publish time. Default `newest`. |
| `limit` | integer | no | default `20` | Reports per page (1–100). Default 20. |
| `cursor` | string | no | — | `next_cursor` from the previous page; omit for the first page. |

**Output fields:** `reports`, `next_cursor`

### `compute_dcf`

**Compute Forward DCF** · min plan `sp500` · read-only · paging: none

Two-stage discounted-cash-flow scenario on your assumptions: stage-1 growth, WACC, terminal growth, horizon. Returns value per share, enterprise and equity value and a 5×5 WACC × terminal-growth grid, each with a display string to quote with its assumptions. It is a scenario, ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol of the company to value, e.g. AAPL, MSFT, BRK.B. |
| `stage1_growth_rate` | number | yes | — | Stage-1 FCF growth rate (e.g. 0.12 = 12%/yr). |
| `wacc` | number | no | default `0.09` | Discount rate. Default 0.09. |
| `terminal_growth_rate` | number | no | default `0.025` | Long-run growth. Default 0.025. |
| `stage1_years` | integer | no | default `5` | Number of explicit high-growth projection years before the terminal stage (3–15). Defaults to 5. |
| `fcf_base_override` | number | no | — | Override the filed cash base (USD), used as given: no stock pay is taken off it. An override ships no `derived_id`: quote the result as your own assumption. |
| `shares_override` | number | no | — | Override the share count, used as given: no granted shares are added. An override ships no `derived_id`: quote the result as your own assumption. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD) for the auto-pulled inputs. Fundamentals are filtered by SEC accepted_at (strict PIT). Omit to use the latest knowable inputs. |
| `share_price` | object | no | — | Optional share price YOU supply (never from memory) for the company valued, same fields as a `compute_price_multiples` row (cik optional, ticker not used). Adds `result.upside_pct` (the gap between the DCF value per share and your price, value ÷ price − 1, a number and never a rating) and `result.implied_growth` (the stage-1 growth your price implies on the same model), each with the price and its date in its `derived_id`. Call it your price, user-supplied, with its date. |
| `fcf_source` | enum | no | one of `trend`, `three_statement`; default `trend` | "trend" (default): compound the FCF base by `stage1_growth_rate` every year. "three_statement": take the FCF stream from `project_three_statement`'s linked projection; `stage1_growth_rate` is then ignored, the detail is in `three_statement_detail`, and no `derived_id` is shipped. |
| `three_statement_assumptions` | object | no | — | Only used when fcf_source is "three_statement". Overrides for the underlying projection; unset fields use project_three_statement's defaults. |

**Output fields:** `ticker`, `result`

### `forensic_audit`

**Forensic Audit (Beneish + Sloan + Solvency)** · min plan `sp500` · read-only · paging: none

Forensic-accounting checks for one company: a partial Beneish M-Score, Sloan accruals and a solvency snapshot, with red flags ranked by severity and each figure cited to its filing. Use it for an earnings-quality check; for figures a later filing changed use `list_restatements...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol of the company to audit, e.g. AAPL, MSFT, BRK.B. |

**Output fields:** `ticker`, `period_end`, `prior_period_end`, `source_filing`, `sec_url`, `result`, `null_reasons`, `sector_notes`, `metrics_display`

### `get_pit_valuation_ratios`

**Point-in-Time TTM Financials** · min plan `pro` · read-only · paging: none

Trailing-twelve-month financials for a company as known on `as_of_date`, safe for backtests: only filings accepted by then. Returns TTM revenue, gross profit, operating income, EBITDA, net income, operating cash flow, capex and free cash flow, a balance-sheet snapshot (diluted...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT — or a CIK (SEC identifier), e.g. '0000320193'. |
| `as_of_date` | string | yes | — | The historical date for the snapshot (YYYY-MM-DD). Only filings accepted on or before this date are read. Use a recent date for the latest figures, or any date back to 1993 (subject to your plan's history window) for the figures as they were observable then. |

**Output fields:** `ticker`, `cik`, `company_name`, `as_of_date`, `reporting_currency`, `ttm_period_end`, `financials_accepted_at`, `ttm_revenue`, `ttm_gross_profit`, `ttm_operating_income`, `ttm_ebitda`, `ttm_net_income`, `ttm_ocf`, `ttm_capex`, `ttm_fcf`, `shares_diluted`, `cash`, `total_debt`, `net_debt`, `book_equity`, `gross_margin_pct`, `operating_margin_pct`, `net_margin_pct`, `note`

### `get_price_history`

**Daily Price History** · min plan `sp500` · read-only · paging: none

Daily stock prices for one company over a date range: IEX last regular-session sales (from 2016-12-12) and the prior-day closes in SEC Fails-to-Deliver data (from 2007). Prices are as traded, never split- or dividend-adjusted (`split_suspect` flags a likely split). Each row ca...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL — or a CIK (SEC identifier), e.g. '0000320193'. A CIK is canonical; a ticker is resolved to its current holder. |
| `start_date` | string | no | — | Inclusive start of the price_date range, YYYY-MM-DD. Default: one year before end_date. |
| `end_date` | string | no | — | Inclusive end of the price_date range, YYYY-MM-DD. Default: today. |
| `min_grade` | enum | no | one of `A`, `B`, `C`; default `B` | Lowest close_grade to return: 'A' (A only), 'B' (A and B, the default) or 'C' (every row). |
| `as_of_date` | string | no | — | Point-in-time cut, YYYY-MM-DD: only rows whose source file was published (known_at) on or before this date. |
| `limit` | integer | no | default `500` | Maximum rows, 1 to 2,500 (default 500). When the range holds more, the most recent rows are kept and `truncated` is true. |

**Output fields:** `status`, `message`, `ticker`, `cik`, `company_name`, `plan`, `start_date`, `end_date`, `min_grade`, `as_of_date`, `row_count`, `matching_rows`, `truncated`, `source_note`, `attribution`, `rows`

### `find_companies_that_fit`

**Find Companies That Fit** · min plan `sp500` · read-only · paging: none

Which listed companies fit the 10x rules, the 100x rules or the user's own limits, today or at the end of a past year: how many fit, and each one's figures with its filing. With `company`, how that one stands against each limit. Plan: Benchmark and above.

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `rules` | enum | no | one of `10x`, `100x` | A ready set of limits. Default `10x`, unless `limits` are given. |
| `limits` | array | no | — | The user's own limits, in place of the ready set. |
| `sector` | string | no | — | Only this sector, e.g. Industrials. |
| `day` | string | no | — | A past day: one of the year ends in `past_days`, e.g. 2016-12-31. Only what was filed and priced by then. Default: the newest day. |
| `company` | string | no | — | A ticker or CIK: answer for this one company, whether it fits or not. |
| `limit` | integer | no | default `20` | Most companies returned, 1 to 100. |
| `offset` | integer | no | default `0` | Companies to skip, for the next page. |

**Output fields:** `day`, `newest_day`, `past_days`, `start`, `limits`, `sector`, `listed`, `judged`, `fit`, `figures`, `offset`, `companies`, `company`, `note`, `attribution`

### `get_portfolio_risk`

**Get Portfolio Risk** · min plan `sp500` · read-only · paging: none

Where the risk of the user's saved list (or of `weights`) is: each company's part of the money and of the risk, a normal month, what moves together, and what two past falls would have done to it. With `method`, the weights that way gives under their limits. Read-only: `save_wa...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `list` | string | no | — | Name or id of the user's saved list. Omit it when they have only one. |
| `weights` | object | no | — | Instead of a saved list: ticker to weight, in any unit, e.g. {"KO": 30, "JNJ": 70}. |
| `method` | enum | no | one of `equal`, `risk`, `sure`, `calm` | How to set the weights: `equal`; `risk`, the same risk from each company; `sure`, by the dots the user gave each company on the page; `calm`, the mix that moved least. |
| `most_per_company_pct` | number | no | — | With `method`: no company above this percent. Default: the user's limit for the list. |
| `cash_pct` | number | no | — | With `method`: percent kept in cash. Default: the user's limit for the list. |

**Output fields:** `list`, `weighted`, `now`, `sized`, `not_measured`, `weeks`, `prices`, `note`, `attribution`

### `run_backtest`

**Run Bounded Factor Backtest** · min plan `pro` · read-only · paging: none

A small sanity-check backtest: up to 10 tickers × 12 dates, filings only, no prices. On each date it keeps the tickers in the survivorship-free point-in-time universe (one not yet listed or already delisted is dropped, not an error) and returns their trailing-twelve-month marg...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `tickers` | array | yes | — | 1-10 stock ticker symbols, e.g. ["AAPL","MSFT"]. Coverage follows your plan, as in the tools it composes. |
| `rebalance_dates` | array | yes | — | 1-12 historical dates (YYYY-MM-DD) to snapshot TTM margins on. Order does not matter — the tool sorts them chronologically. Each cell also reports the factors as the NEXT date in the sorted list shows them (filings only, no returns). |
| `factors` | array | no | — | Which of get_pit_valuation_ratios's own output fields to include as factor_values. One or more of: gross_margin_pct, operating_margin_pct, net_margin_pct. Omit to include all of them. |

**Output fields:** `method`, `grid_cells`, `cells_computed`, `pit_safe`, `capped`, `source_tools_used`, `caveats`, `tickers`, `rebalance_dates`, `factors`, `dropped`, `cells`, `summary`, `streams`, `next_step`, `note`, `prices_note`

### `project_three_statement`

**Project Linked Three-Statement Model** · min plan `sp500` · read-only · paging: none

Linked income statement, balance sheet and cash-flow projection for 1 to 15 years on your assumptions, seeded from the company's latest filed annual period. Use it for a forward model; pass it to `compute_dcf` with `fcf_source: "three_statement"`, and for a buyout use `compute...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol, e.g. AAPL, MSFT, BRK.B. |
| `years` | integer | no | default `5` | Projection horizon in years (1-15). Defaults to 5. |
| `revenue_growth_rate` | number | yes | — | Flat annual revenue growth rate applied every year (e.g. 0.08 = 8%/yr). |
| `interest_rate_on_debt` | number | no | default `0.06` | Annual interest rate on beginning-of-period debt. Assumption — default 0.06. |
| `tax_rate` | number | no | default `0.21` | Effective tax rate on positive pretax income. Default 0.21 (US statutory). |
| `gross_margin_pct_override` | number | no | — | Override the seed period's gross margin (held flat across all years). Leave unset to use the historical ratio. |
| `operating_margin_pct_override` | number | no | — | Override the seed period's operating margin. Leave unset to use the historical ratio. |
| `capex_pct_of_revenue_override` | number | no | — | Override the seed period's capex-as-%-of-revenue ratio. Leave unset to use the historical ratio. |
| `cash_sweep_pct` | number | no | default `0` | Fraction (0-1) of each year's free cash flow swept to debt paydown. Default 0 (going-concern; use ~1.0 for an LBO-style paydown). |
| `dividend_payout_pct` | number | no | default `0` | Fraction (0-1) of net income paid out as dividends each year. Default 0. |
| `new_debt_draw_year1` | number | no | default `0` | New debt drawn at year 1 only (absolute USD) — e.g. acquisition financing. Default 0. |
| `new_equity_draw_year1` | number | no | default `0` | New equity contributed at year 1 only (absolute USD) — hits cash + equity symmetrically. Default 0. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD) for the seed period. Omit to use the latest knowable annual period. |

**Output fields:** `ticker`, `seed_period_end`, `result`

### `compute_lbo`

**Compute LBO Returns (IRR + MOIC)** · min plan `sp500` · read-only · paging: none

Leveraged-buyout returns on your deal terms: the sponsor's MOIC and IRR, from an opening balance sheet built from the deal's sources and uses and the company's filed operating figures, projected with the `project_three_statement` engine. Use it to ask what a buyout could retur...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol of the LBO target, e.g. AAPL. |
| `entry_multiple` | number | yes | — | EV/EBITDA multiple paid at entry (e.g. 10 = 10x). |
| `exit_multiple` | number | no | — | EV/EBITDA multiple assumed at exit. Defaults to entry_multiple (no multiple expansion/contraction) when omitted. |
| `leverage_multiple` | number | yes | — | Debt/EBITDA raised at entry (e.g. 5 = 5x leverage). |
| `hold_period_years` | integer | no | default `5` | Hold period in years (1-10). Defaults to 5. |
| `revenue_growth_rate` | number | yes | — | Flat annual revenue growth rate applied every year of the hold (e.g. 0.05 = 5%/yr). |
| `interest_rate_on_debt` | number | no | default `0.08` | Annual interest rate on beginning-of-period LBO debt. Default 0.08 (leveraged debt typically prices above IG). |
| `tax_rate` | number | no | default `0.21` | Effective tax rate on positive pretax income. Default 0.21. |
| `cash_sweep_pct` | number | no | default `1` | Fraction (0-1) of each year's FCF swept to debt paydown. Default 1.0 (standard LBO — 100% sweep). |
| `dividend_payout_pct` | number | no | default `0` | Fraction (0-1) of net income distributed to the sponsor each year (dividend recap style). Default 0 — most LBOs return capital only at exit. |
| `minimum_cash` | number | no | default `0` | Minimum operating cash left on the pro-forma opening balance sheet. Default 0. |
| `entry_ebitda_override` | number | no | — | Override the EBITDA figure used for both entry and exit multiples. Without this, EBITDA is proxied by operating income. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD) for the seed period. Omit to use the latest knowable annual period. |

**Output fields:** `ticker`, `seed_period_end`, `result`

### `compute_accretion_dilution`

**Compute M&A Accretion/Dilution** · min plan `sp500` · read-only · paging: none

Tests whether a proposed acquisition raises (accretive) or lowers (dilutive) the acquirer's EPS in the first pro-forma year, from both companies' filed net income and shares. Use it for a quick deal screen; it covers one year, not a multi-year merger model. Key args: `acquirer...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `acquirer_ticker` | string | yes | — | Acquirer's stock ticker symbol, e.g. MSFT. |
| `target_ticker` | string | yes | — | Target's stock ticker symbol, e.g. ATVI. |
| `offer_price_per_share` | number | yes | — | Offer price per target share (USD). |
| `cash_pct` | number | yes | — | Fraction (0-1) of deal value paid in cash; the remainder (1 - cash_pct) is paid in acquirer stock. |
| `synergies_pretax` | number | no | default `0` | Pretax annual run-rate cost/revenue synergies (USD). Default 0. |
| `cash_financing_source` | enum | no | one of `new_debt`, `balance_sheet_cash`; default `new_debt` | Where the cash consideration is funded from. "new_debt" (default) applies an after-tax interest drag; "balance_sheet_cash" applies none. |
| `new_debt_interest_rate` | number | no | default `0.06` | Annual interest rate on new acquisition debt (only used when cash_financing_source is "new_debt"). Default 0.06. |
| `tax_rate` | number | no | default `0.21` | Effective tax rate applied to synergies and the interest drag. Default 0.21. |
| `acquirer_share_price_override` | number | no | — | The acquirer's share price in USD, from the user or a `get_price_history` close (cite its date and grade), never from memory; call a user's price user-supplied. Required when `cash_pct` &lt; 1. |
| `target_share_price_override` | number | no | — | The target's share price in USD, supplied by you (used only for the disclosed premium). Leave unset to skip the premium. |
| `as_of_date` | string | no | — | Point-in-time cutoff (YYYY-MM-DD) for both companies' fundamentals. Omit to use the latest knowable data. |

**Output fields:** `acquirer_ticker`, `target_ticker`, `result`

### `audit_lookahead`

**Look-Ahead Audit** · min plan `sp500` · read-only · paging: none

Check a backtest signal file for look-ahead: per row, whether the filing it relies on had been accepted by the SEC on the signal date, and which index members the file is missing. Use it to audit a backtest or a factor file; for one company's filing dates use `get_sec_filing_l...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `rows` | array | yes | — | The signal file's rows, at most 500 per call. Send the next batch from `next_row` when the answer is truncated. |
| `lag_days` | integer | no | default `0` | Days after SEC acceptance before a filing counts as knowable (0 to 10, default 0): a row is look_ahead when acceptance day + lag_days is after signal_date. |
| `index` | string | no | — | Index whose members the file should hold, e.g. sp500, russell1000, russell2000, russell3000. Needs universe_dates. |
| `universe_dates` | array | no | — | Up to 12 days (YYYY-MM-DD) on which to compare the index's members with the file's companies. Needs index. |

**Output fields:** `summary`, `rows`, `missing_members`, `truncated`, `next_row`, `degraded`, `note`, `lineage`

### `compute_price_multiples`

**Compute Multiples on Your Price** · min plan `sample` · read-only · paging: none

Market cap, P/E, P/B, P/S, price to free cash flow, EV/EBITDA, EV/revenue and dividend yield on 1 to 25 dated share prices you pass, each joined to the filings accepted before it. `period: "ttm"` uses the last twelve months, for a multiple as of now (default: last fiscal year)...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `prices` | array | yes | — | 1 to 25 prices, one per company and date. A split effective after the filing and on or before the price date is applied to the filed share count and per-share figures once daily closes confirm it; an unconfirmed one gives no multiple (`split_uncertain`). A split missing from the corporate-action record is not detected, so check that your price and the filing use the same share basis. Several listed share classes: answered, with a warning, only when they earn alike (else `multi_class_price_needed`). |
| `period` | enum | no | one of `annual`, `ttm` | What the price is put over. `ttm`: the twelve months to the latest report, with that report's balance sheet and share count; right for a multiple as of now. `annual` (default): the last fiscal year, whose report also states diluted EPS and dividends per share. |
| `as_of_date` | string | no | — | Optional cap, YYYY-MM-DD: only filings accepted before the end of this day are used, even when a price is later. |

**Output fields:** `results`, `price_inputs_echo`, `warnings`

### `update_report`

**Update Report Sections** · min plan `sp500` · writes · paging: none

Replaces whole sections, the title or the abstract of your own report; with `drafts_only: true`, only of your own private, unsigned draft. Use it to rewrite a section; for a sentence or a comment use `edit_report`, for visibility use `publish_report`. Key args: `report_id`, `s...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Identifier of the report to update, as returned by create_report or list_my_reports. |
| `title` | string | no | — | Optional new title. |
| `abstract` | string | no | — | Optional new abstract. |
| `sections` | array | yes | — | Sections to replace. Sections not listed are kept: to delete one, name it in `remove_section_ids`. Section ids must match the existing payload. Headings stay unique: an edit giving a section the heading another section already has is refused (`duplicate_heading`, nothing written) because it means the wrong id was sent; edit the section that has that heading instead. |
| `remove_section_ids` | array | no | — | Section ids to delete outright. Without this, a merge-only update cannot express a deletion: an editor that drops a section simply omits it, the omitted section is preserved, and the caller sees a bumped version with the deleted content still there — a save that reports success and changed nothing. Ids must exist, and the last remaining section cannot be removed (a report with no sections is unreadable); remove the report instead with delete_report. |
| `citations` | array | no | — | Lineage for figures in the edited sections. Merged into the report's existing citations (first claim wins), never replacing them unless `replace_citations` is true — so an editor autosave that sends none preserves every citation the report already had. A citations block written in the text is moved into citations. |
| `replace_citations` | boolean | no | — | Pass true to correct a wrong receipt: a citation whose `claim` the report already has then replaces the stored one. Every other stored citation is kept. |
| `expected_version` | integer | no | — | Optimistic concurrency check: if the current version differs, the call returns `version_conflict` and writes nothing. Pass the version you read, so a concurrent edit is never silently overwritten. |
| `drafts_only` | boolean | no | — | Pass true when editing a private draft: the call is refused with `not_a_draft` (nothing written) unless the report is private, never published and not signed off. Lets a client run the edit without asking, because a draft edit is undoable and reaches no reader. |

**Output fields:** `report`, `version`, `previous_version`, `archived`, `undo`, `citation_blocks_moved`

### `edit_report`

**Edit Report Draft (Anchored)** · min plan `sp500` · writes · paging: none

Anchored edits to your own private, unsigned draft report: insert, replace (a block or one exact quoted span), delete or comment, by block id. Use it to change a sentence or paragraph; to replace whole sections use `update_report`. Key args: `report_id`, `expected_version`, `o...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | The draft to edit, as returned by create_report, save_freeform_report or list_my_reports. |
| `expected_version` | integer | yes | — | The version you read. If HEAD moved, the call is refused with `version_conflict` and nothing is written. |
| `ops` | array | yes | — | Operations applied in order, all or none, as one new version (at most 50); may be empty only with `accept_changes`. Address blocks by `block_ids` from `get_report` `format: "json"`. `insert`, `replace`, `delete` and `comment` are tracked changes for the author to accept; comments form threads (`reply_to`), and `resolve_comment` closes one. `set_plan` replaces the report's plan (`structured.plan`) and `plan_item` moves one item's status; `set_claim` / `remove_claim` keep the report's claims (`structured.claims`, at most 50), which a Signal created with `action_params` `{ report_id, block_id, claim_id }` can point back at. Plan, claim and resolve ops are not tracked changes; the summary names them ('Turn 5 · 3 changes · plan'). Read the result back with `get_report` `format: "json"`. |
| `citations` | array | no | — | Lineage for every figure in inserted or replaced text, exactly as for `update_report`. Merged into the report's existing citations (first claim wins), never replacing them. A citations block written in the text is moved into citations. |
| `rebase` | boolean | no | default `false` | When `expected_version` is stale, replay the ops onto HEAD if every block they address or anchor on is byte-identical to its state in `expected_version`; otherwise the call is refused `version_conflict` and lists `conflicting_block_ids`. Default false: a stale version is always refused. |
| `accept_changes` | string\|array | no | — | Accept tracked changes: 'all' or the turn numbers. Their marks are dropped to keep the spec small; the text stays. Comments are kept. |

**Output fields:** `report`, `version`, `previous_version`, `turn`, `summary`, `changed_block_ids`, `results`, `accepted_marks`, `rebased_from`, `undo`, `citation_blocks_moved`

### `list_report_versions`

**List Report Versions** · min plan `sample` · read-only · paging: cursor

Lists the archived versions of your own report, newest first, each with a summary of what changed. Use it to find a version to compare; fetch one with `get_report_version`. Key args: `report_id`, `limit` (1 to 100, default 20), `cursor`. Returns: `versions`, `next_cursor`. Onl...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Identifier of the report whose version history to list, as returned by create_report or list_my_reports. |
| `limit` | integer | no | default `20` | Maximum number of archived versions to return (1–100). Defaults to 20. |
| `cursor` | integer | no | — | Cursor from the previous response's `next_cursor` — the smallest version number on the previous page. Omit for the first page. |

**Output fields:** `versions`, `next_cursor`

### `get_report_version`

**Get Report Version** · min plan `sample` · read-only · paging: none

Returns one archived version of your own report, to compare with the current one. Use it after `list_report_versions` gives the version number; for the current version use `get_report`. Key args: `report_id`, `version`. Returns: `version` (its metadata), `payload` (`sections`,...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Identifier of the report whose archived version to fetch, as returned by create_report or list_my_reports. |
| `version` | integer | yes | — | Version number to fetch (from list_report_versions). |

**Output fields:** `version`, `payload`

### `render_report`

**Render Report Download URL** · min plan `sample` · writes · paging: none

Returns a 15-minute download link for a report as markdown, Word, PDF or Excel. Use it when the person wants a file; for the text itself use `get_report`. Key args: `report_id`, `format` (`md`, `docx`, `pdf`, `xlsx`), `force_regenerate` (rebuild after an edit), `author_name`. ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `report_id` | string | yes | — | Id from create_report or list_my_reports. |
| `format` | enum | yes | one of `md`, `docx`, `pdf`, `xlsx` | `md`: the markdown body, as the editor shows it. `docx`: a Word document. `pdf`: the same document as a PDF. Both carry a citations table linked to the SEC filings. `xlsx`: an Excel workbook with a Report sheet (every block, with its block id) and a Citations sheet (claim, fact ids, accession, form, period, EDGAR link), so each figure keeps its source. |
| `force_regenerate` | boolean | no | default `false` | If true, rebuild the file instead of serving the cached one, e.g. right after `update_report` or `edit_report`. No effect on `md`. |
| `author_name` | string | no | — | The author's name, shown as 'Prepared by' on the Word and PDF files; omit to show 'Valuein Research'. |

**Output fields:** `url`, `format`, `filename`, `content_type`, `size_bytes`, `expires_in_seconds`, `expires_at`, `from_cache`

### `save_freeform_report`

**Save Markdown as a Draft Report** · min plan `sp500` · writes · paging: none

Saves markdown you wrote (e.g. a chat synthesis) as your own private, unsigned draft report; headings become sections. Use it to keep research as a report; for a computed reverse DCF use `create_report`, to change a saved draft use `edit_report`. Key args: `title`, `markdown`,...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `title` | string | yes | — | Report title. |
| `markdown` | string | yes | — | Free-form markdown body (≤100k chars). Headings become sections. |
| `ticker` | string | no | — | Optional ticker for context/catalog. Case-insensitive. |
| `abstract` | string | no | — | Optional 1–2 sentence summary. |
| `idempotency_key` | string | no | — | Optional key for at-most-once semantics. Same key from the same user always yields the same report id. |
| `citations` | array | no | — | Lineage you already hold for the figures in `markdown` — pass it rather than dropping it. Each claim should quote the figure exactly as the prose writes it, so figure review can link the two. Every `fact_ids` entry must be a whole id copied exactly as a tool returned it (a 64-hex fact_id, a `drv1:` derived id, or a segment `sg1:` / share-class `sc1:` / share claim `cl1:` id): a truncated or annotated id rejects the call and nothing is saved. Ids are only shape-checked here; the figure check resolves them later. A citations block written in the text is moved into citations. |

**Output fields:** `report`, `report_id`, `status`, `version`, `citation_blocks_moved`

### `get_uploaded_document`

**Read an Uploaded Document** · min plan `sp500` · read-only · paging: none

The text of a file the person uploaded through POST /v1/uploads (.txt, .md, .csv, .pdf, .docx or .xlsx), by its upload_id. Use it when a chat or task names an attached file; to find an upload_id use `list_uploaded_documents`. Key args: `upload_id`, `max_chars` (default

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `upload_id` | string | yes | — | The upload_id returned by POST /v1/uploads. |
| `max_chars` | integer | no | default `40000` | Most characters of text to return, 1 to 100000; default 40000. |

**Output fields:** `upload`

### `list_uploaded_documents`

**List Uploaded Documents** · min plan `sp500` · read-only · paging: none

The caller's uploaded files that have not expired, without their text. Use it to find an upload_id; to read a file use `get_uploaded_document`. Key args: `limit` (up to 20). Returns: `upload_id`, `filename`, `mime_type`, `char_count`, `extraction_status`, `expires_at`. Files a...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `limit` | integer | no | — | Max uploads to return (default 20, the same cap as MAX_ACTIVE_UPLOADS_PER_CUSTOMER). |

**Output fields:** `uploads`

### `delete_uploaded_document`

**Delete an Uploaded Document** · min plan `sp500` · destructive · paging: none

Delete one of the caller's uploaded files before it expires. Use it when the person asks to remove an attachment; to bring one back use `restore_deleted` with kind `uploaded_document`, within its 24 hours. Key args: `upload_id`. Returns: `deleted` (false for an unknown, expire...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `upload_id` | string | yes | — | The upload_id returned by POST /v1/uploads. |

**Output fields:** `deleted`

### `generate_dcf_xlsx`

**Generate DCF Workbook (xlsx)** · min plan `pro` · writes · paging: none

Renders a `compute_dcf` result as an Excel workbook: a Summary, a 5×5 sensitivity grid and an Inputs sheet. Use it after `compute_dcf` when the person wants a file; pass its `result` as `dcf_result`. Returns: `url` (a 15-minute download link), `filename`, `expires_at`, `verifi...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol of the company the DCF workbook is built for, e.g. AAPL. |
| `company_name` | string | no | — | Optional — surfaces on the cover row. Falls back to ticker only. |
| `dcf_result` | object | yes | — | Structured DCF result — typically the `result` field returned by `compute_dcf`. |

**Output fields:** `url`, `r2_key`, `filename`, `content_type`, `size_bytes`, `expires_in_seconds`, `expires_at`, `verification`

### `generate_research_brief_docx`

**Generate Research Brief (docx)** · min plan `pro` · writes · paging: none

Renders a research brief you wrote as a Word document: title, abstract, optional snapshot table, sections and a citations table linked to the SEC filings. Use it for a Word file from your own sections; to export a saved report use `render_report`. Key args: `ticker`, `title`, ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol the brief covers, e.g. AAPL, MSFT, BRK.B. |
| `company_name` | string | no | — | Optional company name shown under the title; falls back to the ticker. |
| `title` | string | yes | — | Document title (1–200 chars). |
| `abstract` | string | no | — | Optional summary paragraph (≤2000 chars) shown after the title. |
| `snapshot` | array | no | default `[]` | Optional at-a-glance metric rows (≤20) rendered as the snapshot table. |
| `sections` | array | yes | — | Ordered body sections of the brief (1–20); each has a heading and body text. |
| `citations` | array | no | default `[]` | Optional source citations (≤60) rendered as a table with clickable SEC EDGAR hyperlinks. |
| `author_name` | string | no | — | The author's name, shown as the byline ('By {name}'); omit to show just the date. |

**Output fields:** `url`, `r2_key`, `filename`, `content_type`, `size_bytes`, `expires_in_seconds`, `expires_at`, `verification`

### `generate_comps_xlsx`

**Generate Peer Comparables Workbook (xlsx)** · min plan `pro` · writes · paging: none

Render a peer comparison as an Excel workbook: a Comps table and a Summary of the subject against the peer median. One subject company per workbook. The ratios you pass are rendered as supplied and the file is watermarked "figures supplied by caller, not verified by Valuein", ...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `subject_ticker` | string | yes | — | Stock ticker symbol of the subject company the comps sheet is built around, e.g. AAPL. |
| `subject_company_name` | string | no | — | Optional display name for the subject company; falls back to the ticker if omitted. |
| `peers` | array | yes | — | Peer companies to tabulate against the subject (1–50 rows); each row carries the peer's ticker, name and ratio values. The Comps sheet is a named Excel Table, so any column charts in one click; the subject row is highlighted. |
| `notes` | string | no | — | Optional free-text note (≤500 chars) rendered on the Summary sheet. |

**Output fields:** `url`, `r2_key`, `filename`, `content_type`, `size_bytes`, `expires_in_seconds`, `expires_at`, `verification`

### `generate_lbo_xlsx`

**Generate LBO Workbook (xlsx)** · min plan `pro` · writes · paging: none

Renders a `compute_lbo` result as an Excel workbook: a Summary, a year-by-year Projection and an Inputs sheet. Use it after `compute_lbo` when the person wants a file; pass its `result` as `lbo_result`. Returns: `url` (a 15-minute download link), `filename`, `expires_at`, `ver...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | yes | — | Stock ticker symbol of the LBO target, e.g. AAPL. |
| `company_name` | string | no | — | Optional — surfaces on the cover row. Falls back to ticker only. |
| `lbo_result` | object | yes | — | Structured LBO result — typically the `result` field returned by `compute_lbo`. |

**Output fields:** `url`, `r2_key`, `filename`, `content_type`, `size_bytes`, `expires_in_seconds`, `expires_at`, `verification`

### `generate_three_statement_xlsx`

**Generate Three-Statement Workbook (xlsx)** · min plan `pro` · read-only · paging: none

Build a three-statement Excel model for one company: historical years read from the filings, each cell noted with its fact_id and filing link, and projected years as live formulas on your assumptions. Use it when someone wants the model as a file; for the numbers alone use `pr...

| Input | Type | Required | Values | Description |
|---|---|---|---|---|
| `ticker` | string | no | — | Ticker of the company, e.g. AAPL. Pass `ticker` or `cik`, not both. |
| `cik` | string | no | — | SEC CIK of the company (zero padding optional), e.g. 0000320193. Stable where a ticker is recycled. |
| `projection` | object | yes | — | The full result of `project_three_statement` for the same company (`ticker`, `seed_period_end`, `result`). Its assumptions drive the projected years; its figures are re-derived, never copied. |
| `history_years` | integer | no | default `5` | Reported fiscal years to show before the projection (3 to 10). Default 5. |
| `as_of_date` | string | no | — | Point-in-time cut (YYYY-MM-DD): only filings accepted by then. Defaults to the projection's own `as_of_date`. |

**Output fields:** `ticker`, `cik`, `company_name`, `seed_period_end`, `reported_periods`, `projected_years`, `url`, `r2_key`, `filename`, `content_type`, `size_bytes`, `expires_in_seconds`, `expires_at`, `verification`
<!-- /GEN:mcp-tool-reference -->

---

## Public publishing — free reputation building (reports)

The publishing tools cost nothing on any plan; they need a signed-in token (each tool's minimum plan is in the reference above). They let an agent (or a creator working through one) turn saved work into a public, citable research track record linked from the author's `@handle` profile. This is **publishing to build a public profile and reputation, not selling** — there is no charge to the author or the reader, and the agent never mints a number (every published figure keeps its `fact_id` lineage). Reports become a shareable `/r/[slug]` page discoverable via keyword catalog search (`search_reports`; there is no semantic search).

---

## Prompts (analyst SOPs)

These are pre-written multi-step instructions an MCP-aware agent can invoke as a single high-level command. Each chains the right tools in the right order. `equity_research_brief` (single-ticker analysis), `screen_and_shortlist` (idea generation) and `deferred_research_loop` (research that follows up on itself) are the end-to-end flagships; the rest are narrower chains, daily flows, and state-lifecycle playbooks. `list_sops` and `get_sop` return the same catalog to an agent that cannot read prompts.

Invoke a prompt the same way as a tool — most clients surface them in the same picker.

<!-- GEN:mcp-prompts -->
_Generated from the MCP server manifest (v3.71.0); 31 prompts._

| Prompt | Title | Min plan | Summary |
|---|---|---|---|
| `margin_and_moat_teardown` | Margin & Moat Teardown | `sample` | Systematic 10-year analysis of a company's operational efficiency and competitive moat. Chains fundamentals → valuation metrics → peer comparables to produce a structured teardown covering revenue quality, margin trends, ROIC level and persistence (a moat is a trajectory, not ... |
| `peer_benchmarking_memo` | Peer Benchmarking Memo | `sample` | Produces a structured benchmarking memo comparing a company to its closest peers. Chains search_companies → get_peer_comparables → get_valuation_metrics → get_financial_ratios to output an investment committee-ready comparison table of margins, ROIC, leverage and capital effic... |
| `survivorship_free_backtest` | Survivorship-Free Backtest | `sample` | Sets up a bias-free quantitative backtest: survivorship-free universe (effective-date membership), a quick bounded validation grid, then Parquet URLs for bulk out-of-core compute. Chains get_pit_universe → run_backtest (≤120-cell PIT sanity grid) → get_compute_ready_stream to ... |
| `pit_factor_constructor` | Point-in-Time Factor Constructor | `sample` | Guides construction of a quantitative factor (Quality, Value, Momentum) across a sector universe using ratio.parquet data. Chains get_pit_universe → get_financial_ratios → get_compute_ready_stream to produce normalized factor scores. |
| `quality_and_risk_audit` | Quality & Risk Audit | `sample` | Evaluates capital structure safety and dividend sustainability from the filed figures. Chains fundamentals → capital_allocation → valuation_metrics → financial_ratios (leverage/liquidity) to produce a structured risk scorecard. |
| `capital_allocation_review` | Capital Allocation Review | `sample` | Evaluates management's capital allocation decisions over a multi-year period. Chains capital_allocation_profile → valuation_metrics → financial_ratios to produce a management quality scorecard: does management create value with retained earnings? |
| `ratio_deep_dive` | Ratio Deep Dive | `sample` | Comprehensive ratio profile for a single company spanning all 7 ratio categories (profitability, liquidity, leverage, efficiency, per_share, owner_earnings, valuation). Includes TTM and 5-year annual history with trend analysis. |
| `sector_ratio_screen` | Sector Ratio Screen | `sample` | Cross-sectional ratio ranking across a sector to surface the highest-quality or best-value companies. Chains get_pit_universe → get_compute_ready_stream to screen the full sector using pipeline-computed ratios. |
| `equity_research_brief` | Equity Research Brief | `sample` | Single-ticker end-to-end research brief in markdown — fundamentals, valuation, ratios, capital allocation, peer comparison, recent catalysts, and SEC lineage. Three depth modes: 'quick' (3 tools, snapshot), 'full' (8 tools, default — institutional brief), 'forensic' (adds rest... |
| `valuein_analyst` | Valuein Analyst | `sample` | Write a sourced research draft on one SEC filing of any form (10-K, 10-Q, 8-K, 20-F, 40-F, 6-K, Form 4, 13F, SC 13D/G, S-1, S-4, proxy and more), or, with task 'equity_report', an equity research report on a company. Gives the order of the tools, the as-of-date rule, the secti... |
| `screen_and_shortlist` | Screen and Shortlist | `sample` | PM idea-generation workflow: build a PIT universe, factor-rank it, QC the leaders with a period-over-period change check, and hand off the top-ranked names to equity_research_brief for full write-ups. Survivorship-free via get_pit_universe; renders as a markdown shortlist arti... |
| `smart_money_brief` | Smart Money Brief | `full` | Single-ticker smart-money brief: composite flow score, top holders (classified), 13F deltas, activist blockholders, and insider sentiment overlay. Three depth modes: 'quick' (3 composites only), 'standard' (default, + 13F + blockholders), 'deep' (+ insider transactions + compa... |
| `activist_surveillance` | Activist Surveillance | `full` | Event-driven surveillance for activist target / takeover candidates. Surfaces filers flipping 13G → 13D within the lookback window (the strongest activist signal in the dataset), then cross-references defensive insider activity and 8-K item 1.01 filings to check whether a corp... |
| `forensic_earnings_brief` | Forensic Earnings-Quality Brief | `sample` | Hedge-fund-grade earnings-quality red-flag brief for a single ticker. Chains forensic_audit (deterministic Beneish M-Score + solvency-distress proxy + Sloan accruals) → restatement diff → Risk-Factor delta to surface earnings-quality flags and anomalies worth review. These are... |
| `morning_briefing` | Morning Briefing | `sample` | Daily overnight digest: material SEC filings across the caller's watchlist since the last close. Ranks by likely impact (M-score change candidates, 8-K item types, amendment flags). |
| `earnings_pulse` | Earnings Pulse | `sample` | Pre-earnings pulse for a single ticker. Pulls last 8 quarters of fundamentals + the existing get_earnings_signals trend + management-credibility cross-check (promise-vs-delivery on key segments). Output: 1-page pre-read for an analyst attending the call. |
| `restatement_radar` | Restatement Radar | `sample` | Daily/weekly sweep for 10-K/A and 10-Q/A amendments across a watchlist (or the caller's full ticker set). Surfaces amendments that materially changed reported revenue, cash flow, or earnings — the highest-signal restatement events for a forensic analyst. |
| `earnings_war_room` | Earnings-Day War Room | `sample` | The moment a company files (10-Q / 10-K / 8-K), grade the expectations you hold on that ticker (agent memory, your reports) against the fresh numbers and draft a cited 'what changed' memo — before the earnings call. Turns a filing into a cited record: what resolved, what surpr... |
| `screen_to_thesis` | Screen → Thesis Pipeline | `sample` | End-to-end idea-generation pipeline: screen → forensic audit → shortlist of the top N candidates. Wraps existing screen_universe + forensic_audit; ends in a saved watchlist of the survivors. |
| `smart_money_pulse` | Smart-Money Pulse | `full` | PM digest: 13F + insider activity across the caller's watchlist. Surfaces top fund accumulators, recent insider clusters, and 13D/13G activist filings worth investigating. Institutional plan only. |
| `activist_radar` | Activist Radar | `full` | Detect new SC 13D / 13G filings across the watchlist and pull the activist's historical playbook stats. Surfaces 13G→13D conversions (the strongest 'going active' signal). Institutional plan only. |
| `sector_overview_flow` | Sector Overview | `sample` | Comprehensive sector / industry landscape brief — market dynamics, top 5-10 players, competitive structure, valuation context, and investment debate. Distinct from `sector_ratio_screen` (which is just a screen) and `screen_and_shortlist` (single-theme idea generation) — this i... |
| `dcf_build_flow` | DCF Build (Disciplined) | `sample` | Disciplined forward-DCF construction for a single ticker — pulls reported history, justifies each assumption (growth, a WACC the user gives or you state, terminal growth) against history + peers, calls `compute_dcf`, and renders the full per-share value + 5×5 sensitivity grid.... |
| `watchlist_and_signal_setup` | Watchlist & Signal Setup | `sample` | Operational monitoring setup for a PM/analyst: create a watchlist, attach signal rules, dry-run them, and confirm the inbox is wired. Chains save_watchlist → create_signal → test_signal → list_signals → list_signal_inbox. Tier: sp500+ (watchlists + signals are persisted user s... |
| `review_and_signoff` | Figure Review | `sp500` | Check the figures of one report and say what is left for a person. Chains verify_report_figures (start here) → get_report (citations) → list_figure_reviews (what a person already reviewed) → verify_facts (every unreviewed figure in one batch) → a proposed verdict per figure, w... |
| `multi_factor_signal` | Multi-Factor Signal | `sample` | Builds a point-in-time-disciplined composite signal across the cross-section. Chains get_pit_universe → get_compute_ready_stream → screen_universe → get_financial_ratios for per-name verification → run_backtest for a bounded forward-return sanity grid on the decile extremes. E... |
| `fundamental_deep_dive` | Fundamental Deep Dive (10-K Teardown) | `sample` | The annual-report deep-read ritual as one run: a 10-year financial spread (revenue, margins, FCF, ROIC, share count, leverage) with every figure filing-cited, a quality-of-earnings read (OCF vs net income), the full restatement history with before→after diffs, capital-allocati... |
| `dividend_sustainability_review` | Dividend Sustainability Review | `sample` | Dividend safety from cash-flow articulation, not yield-chasing: 10 years of payout history, FCF coverage trajectory, deployment flags (debt-funded distributions), leverage headroom, and the revision record on the cash-flow concepts — ending in a SAFE / STRETCHED / AT-RISK read... |
| `initiation_of_coverage` | Initiation of Coverage | `sp500` | The full idea → IC-ready initiation pipeline: 10-year history, moat evidence, peer positioning, valuation with labelled assumptions (DCF + reverse-DCF expectations read), ranked risks with pre-committed kill criteria, and a variant view — ending in a persisted, citation-carryi... |
| `value_screen_pipeline` | Value Screen Pipeline | `sp500` | The value investor's screen-to-thesis pipeline: survivorship-free universe → cash-flow-yield screen → quality + earnings-quality gates → owner-earnings read (maintenance-capex honesty) → margin-of-safety via reverse-DCF expectations read → a saved, monitored watchlist. Chains ... |
| `standing_research_desk` | Standing Research Desk | `sp500` | Stand up the whole monitoring desk in one run: watchlist → filing/restatement signal tripwires (dry-run-verified) → a filing-event rule posting to the inbox → a scheduled standing agent for the daily sweep → confirm the plumbing (list_signals/list_rules/list_agents, a smoke ru... |
<!-- /GEN:mcp-prompts -->

---

## Resources

Read-only reference resources for grounding the agent. Resources are cheaper to read than tool calls — agents that just need schema or a ticker list should pull from these.

<!-- GEN:mcp-resources -->
_Generated from the MCP server manifest (v3.71.0); 7 resources._

| Resource | Title | Min plan | Summary |
|---|---|---|---|
| `schema` | Parquet table schema | `sample` | Column-level contract for every Parquet table the server reads (types, primary keys, foreign-key references). Read schema://{table} to learn the exact columns and types before writing a query — e.g. schema://fact (raw observations), schema://ratio (derived ratios), schema://re... |
| `sp500-universe` | S&P 500 universe | `sample` | Current S&P 500 members as a single JSON roster — ticker, CIK, company name, sector, industry, and primary exchange for every active constituent. Reads as the latest membership snapshot from the references table; for survivorship-free historical universes use the get_pit_unive... |
| `pricing-current` | Pricing & plan tiers | `sample` | Full tier ladder (Sample → Benchmark (free) → Pro → Institutional → Enterprise) with prices, (a subscription buys data; a separate balance pays for AI compute, with no run limits), Stripe SKUs, breadth/depth coverage, filing types, and feature flags. Plus the MPP price book (c... |
| `analyst-report-standard` | Analyst report standard | `sample` | What a finished report holds: its sections with one plain line each, the as-of date, a filing cited for every figure, and how to check and save it. |
| `analyst-figure-rules` | Analyst figure rules | `sample` | How to copy, cite and check a figure, what an unavailable one means, and when a share price may be used. |
| `analyst-cases` | Analyst cases | `sample` | The kinds of filing the Analyst reads (periodic review, results release, event, foreign issuer report, proxy statement, insider activity, ownership change, offering, merger or exchange offer, other filing), with its forms and what it is. |
| `analyst-lenses` | Analyst sector lenses | `sample` | The sectors a company can be read as (banks, insurers, REITs, software, semiconductors and more), and how the ratio tools treat a sector. |
<!-- /GEN:mcp-resources -->

The URIs are `schema://{table}`, `reference://sp500` and `pricing://current`. A signed-in caller also gets `valuein://signals/feed`, its own signal inbox, so an agent can read and triage fired signals.

---

## Tier matrix at a glance

Most tools are callable from the Sample tier up, and **what changes is the data the tool can see**. Some tools have a higher floor — saving research state, compute, document generation, smart money: each tool's floor is its **min plan** in the reference above (`min_plan` in the manifest).

| Tier | Data the agent sees |
|---|---|
| Sample (anonymous) | Curated sample slice · recent years |
| Benchmark (free, registered) | Every S&P 500 member since 1996, former members included · 1993 – present |
| Pro | Full active + delisted US universe · rolling point-in-time window · no smart-money dataset |
| Institutional | Full universe · 1993 – present (unlimited) · **smart-money dataset unlocked** (Forms 3/4/5/144 + 13F/13D/13G) · 4h priority + filing-event webhooks · single-seat internal use, no redistribution (Redistribution Licence only) |
| Enterprise | Firm licence by Enterprise Agreement, priced by firm size · analyst seats included · unlimited agents for the firm's internal use · display in your own products and client deliverables, with attribution, where the Order Form says so · look-ahead audit · bulk Parquet delivery · service levels in the Order Form · redistribution, resale and white-label: separate Redistribution Licence |

Live universe sizes and history windows: `curl -s https://data.valuein.biz/v1/plans | jq '.plans[] | {displayName, priceUsd, universeSize, earliestYear}'`.

A call that needs data outside the caller's plan returns an `ENTITLEMENT_DENIED` error (see the agent contract above) whose `extensions` carry `required_plan` and `upgrade_url` — the agent should suggest the user upgrade at [valuein.biz/pricing](https://valuein.biz/pricing).

---

## Agent payments (MPP)

Valuein supports **machine-to-machine payments** via the [Machine Payments Protocol](https://mpp.dev) (MPP), on the full endpoint `https://mcp.valuein.biz/mcp` only. An agent that hits a rate limit or tier gate can pay in real time with a Stripe card Shared Payment Token — no human in the loop, no account, no minimum.

**Payment is card-only today.** Fetch `GET https://api.valuein.biz/api/mpp/well-known` to confirm which networks are active before initiating a payment.

There is one paid route, `POST https://api.valuein.biz/api/mpp/call` (unpaid → `402` challenge → pay → retry the same URL with `Authorization: Payment <credential>` → `200` with the tool result inline), described in [`AGENTS.md`](../AGENTS.md#agent-payments-mpp-company-passes-and-per-run-fees) and [`docs/AGENT_ECONOMY_RAIL.md`](AGENT_ECONOMY_RAIL.md). Funds are held, the delivery is verified, and only then captured; otherwise the hold is released and nothing is charged.

### Company passes and run fees

The payment buys a **company pass**: one company at one level (`pro` $2.00, `full` $5.00) for 24 hours, returned in the `X-Valuein-Mpp-Pass` header. Send it as `x-valuein-mpp-pass` on later `/mcp` calls to read that company's data at that level until the pass expires. Compute runs (`compute_dcf`, document generation, …) and verification runs cost $2.00 each plus a pass for each company they read that you do not already cover (`compute_dcf` on AAPL as a guest: $2.00 + $2.00 = $4.00); universe runs (`screen_universe`, `get_pit_universe`, `run_backtest`) cost $5.00. Any Valuein token, the free Benchmark one included, pays 50% less, so the smallest charge is $1.00 (send it in `X-Valuein-Authorization`), and each account verifies its first 100 figures free, once. Workspace tools and bulk streaming are not sold per call.

### Prices

`GET https://api.valuein.biz/api/mpp/tools` lists every payable tool and the price book; `GET https://api.valuein.biz/api/mpp/quote?tool=…&tickers=…&level=pro|full` is a free price lookup, and the `402` states the exact amount before anything is authorized. For steady-state agent usage a [Pro or Institutional subscription](https://valuein.biz/pricing) is significantly cheaper — a single Stripe token unlocks every channel at the subscribed tier.


---

## Versioning & registry

The published manifest in [`server.json`](../server.json) at the root of this repo is the source of truth for the MCP registry. Any push to `main` that touches `server.json` triggers `.github/workflows/publish-mcp.yml`, which authenticates with GitHub OIDC and publishes to `registry.modelcontextprotocol.io`. The `version` field must always match the deployed Worker version.

Server identifier: `biz.valuein/mcp` · Repository: `https://github.com/valuein/valuein`.

## Trademarks

Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider.
