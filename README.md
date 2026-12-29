[![Valuein](https://www.valuein.biz/valuein/twitter-rounded.png)](https://valuein.biz)

[![PyPI version](https://img.shields.io/pypi/v/valuein-sdk?cacheSeconds=300)](https://pypi.org/project/valuein-sdk/)
[![PyPI downloads](https://img.shields.io/pypi/dm/valuein-sdk?label=pypi%20downloads&cacheSeconds=3600)](https://pypi.org/project/valuein-sdk/)
[![Python 3.11+](https://img.shields.io/badge/python-3.11%2B-blue)](https://pypi.org/project/valuein-sdk/)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-green)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/valuein/valuein?style=flat&cacheSeconds=3600)](https://github.com/valuein/valuein/stargazers)
[![MCP Registry](https://img.shields.io/badge/MCP-registry.modelcontextprotocol.io-blue)](https://registry.modelcontextprotocol.io)
[![Docs](https://img.shields.io/badge/docs-valuein.biz-purple)](https://valuein.biz/developers/catalog)

# Valuein — SEC EDGAR fundamentals for analysts, quants, and AI agents

> **Point-in-time, survivorship-free SEC fundamentals — built for AI agents, safe enough for institutions that fear AI.** Every number is born in a filing and carries a `fact_id`; the model never mints a digit. Streamed as Parquet, queried with DuckDB or natural language, reproducible run to run.

This repository is the **public home and discovery hub** for the Valuein data platform. It hosts the documentation, examples, notebooks, and the [MCP registry manifest](server.json) used by AI agents to find us. The SDK installs from PyPI and the MCP server is hosted, so there is nothing to build here — this is the front door.

```bash
pip install "valuein-sdk>=1.0.0" # data for code
# or add this URL to any MCP-capable AI client:
# https://mcp.valuein.biz/mcp     # data for agents
```

---

## What's in here

| You want to… | Go to |
|---|---|
| Try the SDK in 30 seconds without a token | [Quickstart](#quickstart-30-seconds-no-token) |
| See every channel we ship through | [Distribution channels](#distribution-channels) |
| Check pricing and what each plan unlocks | [Plans & access](#plans--access) |
| See why AI agents are first-class citizens here | [Built for AI agents](#built-for-ai-agents) |
| Connect an AI agent (Claude, Copilot, ChatGPT, Cursor…) | [MCP for AI agents](#mcp-for-ai-agents) |
| Set up the Workspace by role (analyst, PM, quant, creator) | [`docs/WORKSPACE_GUIDE.md`](docs/WORKSPACE_GUIDE.md) |
| Read the data model | [Data model](#data-model) |
| Find a quick recipe by role | [Recipes by role](#recipes-by-role) |
| Run end-to-end Python examples | [`examples/python/`](examples/python/) |
| Run interactive notebooks (Colab) | [`examples/notebooks/`](examples/notebooks/) |
| Read the methodology / SLA / compliance | [Documentation](#documentation) |
| Report a data error or request a feature | [Support & community](#support--community) |
| Contribute an example or notebook | [`CONTRIBUTING.md`](CONTRIBUTING.md) |

---

## The data product

Survivorship-bias-free, point-in-time US fundamentals sourced directly from SEC EDGAR.

- **Every SEC-reporting US public company, across the full EDGAR history** — 10-K, 10-Q, 8-K, 20-F, 40-F, and amendments, for active and delisted companies alike: every bankruptcy, merger, and delisting stays in
- **Raw XBRL tags normalized to canonical `standard_concept` names** plus materialized financial ratios (FY + TTM); unmapped tags are exposed under `'Other'` rather than dropped
- **Parquet tables** — fundamentals, ratios, index membership, restatement events, plus the smart-money and Form ADV adviser tables on the Institutional tier
- **Cloud Parquet** on Cloudflare R2 — stream with DuckDB; no database setup, no local downloads
- **PIT-correct** — every fact carries `filing_date` and millisecond-precision `accepted_at`

Counts move with every snapshot, so this page does not copy them; read them live. `client.manifest()` returns the snapshot id, `last_updated` and your plan's tables; `curl -s https://data.valuein.biz/v1/sample/manifest.json | jq .schema_version` prints the live schema version; `https://data.valuein.biz/v1/plans` gives each plan's universe size and history window; [`docs/data_catalog.md`](docs/data_catalog.md) lists the canonical concepts and ratios.

### Why it's different

| Property | What it means for you |
|---|---|
| 🕒 **Point-in-time** | `filing_date <= trade_date` removes look-ahead bias. `accepted_at` gives intraday resolution for same-day signals. |
| ⚖️ **Survivorship-bias free** | Delisted, bankrupt, and acquired companies remain in every snapshot — your backtest sees the universe the market saw. |
| 📊 **Standardized concepts** | Both the raw XBRL tag (`fact.concept`) and the canonical name (`fact.standard_concept`) are on every row. No hidden mapping table. |
| 🔍 **Checked concept catalog** | Every `standard_concept` carries a `review_confidence`: `1.0` when it passed our automated checks, `0.7` while provisional. It does not mean an accountant reviewed it. |
| 🚀 **DuckDB-native** | Millisecond analytics over remote Parquet via `httpfs`. Zero database provisioning. |
| 🔁 **Append-only restatements** | A `10-K/A` adds a new row — the original stays. Reconstruct the as-reported view of any historical date. |
| 🧾 **Measured, published accuracy** | Annual filings of the S&P 500 universe are tested: does the balance sheet balance, does the cash flow add up. The score and its date are in [`docs/accuracy/baseline.json`](docs/accuracy/baseline.json), and [one DuckDB command](docs/accuracy/README.md#test-the-data-yourself) runs the standard accounting equations on the free sample, with a link to the filing behind every miss. |
| 🔐 **One token, every channel** | The same Bearer token authenticates the SDK, MCP server, and bulk-data API. |

---

## Built for AI agents

Valuein is MCP-first and agent-agnostic: the same typed tool surface works in Claude, Copilot, ChatGPT, Perplexity, Gemini, Grok, Cursor, or your own LangGraph / CrewAI agent. The design goal is simple — **the model never mints a number**. Numbers are born in tools, carried as provenance-tagged facts, and the model is only allowed to arrange words around figures it was handed.

| Guarantee | How it's enforced |
|---|---|
| **Fact-level lineage** | Every figure a tool returns carries a `fact_id` and its source filing; `verify_fact_lineage` round-trips any `fact_id` back to the exact SEC filing URL in one call. |
| **Zero look-ahead** | Every time-series tool accepts `as_of_date` and reconstructs the information set as of that date — the same PIT discipline the Parquet layer enforces for backtests. |
| **Reproducible runs** | Deterministic, idempotent tools: same inputs, same output. No rolling windows, no hidden "latest". Agents can cache, retry, and replay; you can reproduce a run later. |
| **Agent-agnostic state** | Watchlists, signals, reports, agents, scheduled tasks and rules persist server-side across sessions *and across clients* — save a watchlist from Claude today, list it from Cursor tomorrow. |
| **Human-on-the-loop (HOTL)** | Mutating and outward-facing tool actions go through a staged-action approval ledger: the agent proposes, a human approves, and the decision lands in an immutable audit entry. Read-only tools never stage. |
| **Governed managed runs** | Server-side managed agent runs execute at temperature 0 with a model allow-list and destructive-tool stripping — reproducible research, not improvisation. |
| **Public, checkable research** | A published report keeps every figure's `fact_id` and lives on the author's public `@handle` profile, so a reader can trace each number to its filing. |

The full tool reference is in [`docs/MCP_TOOLS.md`](docs/MCP_TOOLS.md); agent-facing runtime instructions are in [`AGENTS.md`](AGENTS.md).

---

## Distribution channels

The same dataset, delivered four ways so it lands where you already work.

| Channel | Audience | Endpoint / install |
|---|---|---|
| **Python SDK** | Quants, engineers, data scientists | `pip install valuein-sdk` · [PyPI](https://pypi.org/project/valuein-sdk/) |
| **MCP server** | AI agents (Claude, Copilot, ChatGPT, Cursor, custom) | `https://mcp.valuein.biz/mcp` · [server.json](server.json) |
| **Web dashboard** | Retail, executives, non-technical users | [valuein.biz](https://valuein.biz) |
| **Bulk data API** | B2B partners, fintech platforms | `https://data.valuein.biz` · [contact us](mailto:sales@valuein.biz) |

A single Stripe-issued token unlocks every channel at your tier — no per-channel billing.

---

## Plans & access

Pricing and feature scope are mirrored from [valuein.biz/pricing](https://valuein.biz/pricing) — the website is the source of truth and our checkout flow routes to the correct Stripe product.

<!-- GEN:plan-table -->
| Plan | Universe | History | Get it |
|---|---|---|---|
| **Sample** | Every S&P 500 member since 1996, former members included | 5 calendar years + YTD | **Free**, no signup: `pip install "valuein-sdk>=1.0.0"` |
| **Benchmark** | Every S&P 500 member since 1996, former members included | Full history | **Free**, [register](https://valuein.biz/signup/free) |
| **Pro** | Full active + delisted universe incl. foreign issuers (20-F, 40-F), fundamentals dataset | Rolling 15 years (from 2011 today) | [Subscribe](https://valuein.biz/checkout?tier=pro&billing=monthly) |
| **Institutional** | Same universe + **smart-money dataset** (insider transactions on Forms 3/4/5/144 + institutional ownership on Forms 13F/13D/13G) | Full history back to 1993 | [Subscribe](https://valuein.biz/checkout?tier=full&billing=monthly) |
| **Enterprise** | A firm licence by Enterprise Agreement, priced by firm size (AUM or staff, whichever is larger) with analyst seats included: you pay for your analysts, not their agents · the whole dataset · unlimited agents for the firm's internal use · signed Order Form, look-ahead audit, bulk Parquet delivery, named contact · display in your own products and client deliverables, with attribution, where the Order Form says so | Full history back to 1993 | [Pricing](https://valuein.biz/pricing) · [sales@valuein.biz](mailto:sales@valuein.biz) |
<!-- /GEN:plan-table -->

Redistribution, resale and white-label are not part of any plan, Enterprise included: data vendors and platforms sign a separate **Redistribution Licence** ([sales@valuein.biz](mailto:sales@valuein.biz)).

Prices, universe sizes, history windows and rate limits are served live; read them instead of a copy:

```bash
curl -s https://data.valuein.biz/v1/plans \
  | jq '.plans[] | {displayName, priceUsd, universeSize, earliestYear, perMinute, perHour}'
```

Each tier removes a *different* buyer objection — Pro removes the universe + history limits on the fundamentals dataset; Institutional adds the smart-money dataset (insider transactions + institutional ownership), unlimited history, filing-event webhooks, and a single-seat internal-use licence (no redistribution); Enterprise is a firm licence for organisations: you pay for your analysts, not their agents. An Enterprise Agreement prices it by firm size with analyst seats included, and adds unlimited agents for internal use, a look-ahead audit, service levels set in the Order Form and, where the Order Form says so, display in your own products and client deliverables with attribution. Redistribution, resale and white-label need a separate Redistribution Licence, which no plan includes.

### How you pay: three parts, no run limits

**Subscribe for the data. Pay only for the AI you use.**

1. **Subscription = data.** Your plan sets how much of the market you can see (companies, years of history, filing types, datasets), plus API rate limits, daily bulk downloads, webhooks, licence and support. Plans: Sample, Benchmark, Pro, Institutional, Enterprise.
2. **Balance = AI work.** One balance pays for Valuein AI chat, agent runs and coverage reads. There are no run limits and no Workspace run fee: a run costs only the AI compute it uses. Every plan includes a monthly compute allowance, and new accounts start with a welcome credit. Using your own Anthropic or OpenAI key costs nothing on our side.
3. **Agent payments = AI agents without an account.** An agent buys a 24-hour company pass or pays a per-run fee, by card, over MPP (below). A subscriber pays the same prices for data outside their plan.

### Agent payments (MPP)

Autonomous AI agents that need data outside their plan can pay by **card** over the [Machine Payments Protocol](https://mpp.dev) — no human checkout loop, no account, no minimum. MPP is the only agent payment method, and it is offered on the full MCP endpoint (`https://mcp.valuein.biz/mcp`) only. The agent calls `POST https://api.valuein.biz/api/mpp/call`, receives a `402` quoting the exact price, pays, and retries the same URL; the data comes back inline. Funds are held first and captured only after the data is delivered, so you are never charged for data you did not receive.

**Payment is card-only today.** Fetch `https://api.valuein.biz/api/mpp/well-known` to see which networks are live before paying.

| What you buy | Price | With any Valuein token |
|---|---|---|
<!-- GEN:mpp-passes -->
| Company pass, `pro` level: one company, every company-data tool, Pro history (from 2011), 24 hours | $2.00 | $1.00 |
| Company pass, `full` level: the same with history back to 1993, plus the smart-money tools, 24 hours | $5.00 | $2.50 |
<!-- /GEN:mpp-passes -->
| Compute run (`compute_dcf`, `forensic_audit`, document generation, …), plus a pass for each company it reads | $2.00 per run | $1.00 |
| Verification run (figure-checking tools, up to 50 figures), plus a pass for each company outside your plan | $2.00 per run | $1.00 |
| Universe run (`screen_universe`, `get_pit_universe`, `run_backtest`) | $5.00 per run | $2.50 |

A compute run on one company you do not already cover is a run plus a pass: `compute_dcf` on AAPL as a guest is $2.00 + $2.00 = **$4.00** ($2.00 with any Valuein token). The smallest charge there can be is $1.00 (a `pro` pass or a compute or verification run, with a token); there is no minimum beyond the price of the call.

The payment returns your pass in the `X-Valuein-Mpp-Pass` header; send it as `x-valuein-mpp-pass` on later `/mcp` calls to reuse it for that company until it expires. Any Valuein token, the free Benchmark one included, pays 50% less, the right-hand column (present it in `X-Valuein-Authorization`), and every account verifies its first 100 figures free, once. Search and provenance tools are free; Workspace tools (watchlists, signals, agents, reports) and bulk streaming are not sold per call. Live prices: `curl -s https://api.valuein.biz/api/mpp/tools`; a `402` quotes the exact amount before anything is authorized. If you pay repeatedly, a [Pro or Institutional subscription](https://valuein.biz/pricing) is cheaper. See [`AGENTS.md`](AGENTS.md) for the full flow.

**The whole pattern — an agent that buys its own data, safely** — is written up as a reference implementation in **[`docs/AGENT_ECONOMY_RAIL.md`](docs/AGENT_ECONOMY_RAIL.md)**: the MPP hold-verify-capture flow, company passes, why it's the safe default, and a runnable demo — [`examples/python/agent_buys_its_own_data.py`](examples/python/agent_buys_its_own_data.py) — that discovers the rail and reads back a live quote for free.

Rate limits per tier are the `perMinute` / `perHour` fields of `https://data.valuein.biz/v1/plans` (the `jq` command under [Plans & access](#plans--access) prints them).

---

## Quickstart (30 seconds, no token)

Pick whichever Python workflow you already use — both work in any virtual environment, and both run the same code below:

```bash
# Option A — pip (universal, ships with Python)
python -m venv .venv && source .venv/bin/activate
pip install "valuein-sdk>=1.0.0"
```

```bash
# Option B — uv (10–100× faster; install from https://docs.astral.sh/uv/)
uv venv && source .venv/bin/activate
uv pip install "valuein-sdk>=1.0.0"
```

> **Zero-friction by design.** No `VALUEIN_API_KEY`? No problem. The SDK detects the missing token and falls back to the SAMPLE dataset (S&P 500, the Sample tier's recent fiscal years); the edge gateway does the same — `GET /v1/{sp500,pro,full}/:table` with no `Authorization` header automatically 302-redirects to `/v1/sample/:table`. The snippet below runs as-is.

```python
from valuein_sdk import ValueinClient

with ValueinClient() as client:
    print(client.me())               # {plan, status, email, createdAt}
    print(client.manifest())         # snapshot id, last_updated, tables
    print(client.tables())           # tables your plan can read (they load on first use)

    df = client.run_query("""
        SELECT r.symbol, r.name, r.sector
        FROM   "references" r
        JOIN   index_membership im ON im.cik = r.cik
        WHERE  im.index_name = 'SP500'
          AND  im.removal_date IS NULL
          AND  r.is_active = TRUE
          AND  r.is_primary_ticker = TRUE    -- one row per company, not per security
        ORDER  BY r.name
        LIMIT  10
    """)
    print(df)
```

That's a real query against the live S&P 500 sample. Add a token only when you need full universe or full history:

```bash
# optional — the sample tier works without a key
export VALUEIN_API_KEY="your_token_here"      # or add this line to a .env file
```

The same code now reads from your tier — no other changes. `ValueinClient()` reads `VALUEIN_API_KEY` from the environment, or from the first `.env` it finds walking up from the working directory; `ValueinClient(api_key="")` forces the free sample whatever the environment holds. The `curl` and DuckDB examples in this repo keep the same token in `$VALUEIN_TOKEN`: it is the same token under a shell-variable name, and the SDK does not read that one.

### Production pattern — context manager, typed errors, pre-built templates

```python
from valuein_sdk import (
    ValueinClient,
    ValueinAuthError,
    ValueinPlanError,
    ValueinRateLimitError,
    ValueinAPIError,
    ValueinError,
)

# Two-level try/except is intentional:
#   outer = init errors raised by ValueinClient.__enter__ (auth, manifest, 503)
#   inner = per-query errors raised by run_query / run_template (rate-limit,
#           plan denial, bad SQL). Each level dispatches by exception type so
#           you can act on the right cause — exit on auth, sleep on rate-limit,
#           upsell on plan, log + skip on a single bad row.

try:
    with ValueinClient() as client:
        try:
            # 1) Build & run a raw SQL query → pandas DataFrame
            sql = "SELECT COUNT(cik) FROM entity"
            result = client.run_query(sql)
            print(result)

            # 2) Run a named SQL template with kwargs (the SDK quotes safely)
            df = client.run_template(
                "fundamentals_by_ticker",
                ticker="AAPL",
                start_date="2020-01-01",
                end_date="2024-12-31",
                form_types=["10-K", "10-Q"],
                metrics=["TotalRevenue", "NetIncome", "OperatingCashFlow"],
            )
            print(df.head())
        except ValueinPlanError:
            print("This query needs a higher plan — see valuein.biz/pricing.")
        except ValueinRateLimitError as e:
            print(f"Rate limited; retry in {e.retry_after}s.")
        except ValueinError as ve:
            # Catch-all for any other per-query failure (validation, bad SQL, etc.)
            print(f"Query failed: {ve}")
except ValueinAuthError:
    raise SystemExit("Token missing or expired — set VALUEIN_API_KEY.")
except ValueinAPIError as e:
    print(f"Gateway error during init (HTTP {e.status_code}).")
except Exception as e:
    print(f"Initialization failed: {e}")
```

The SDK ships named SQL templates for the most common screens, ratios, and PIT backtests. List the ones your installed version carries:

```python
from valuein_sdk import ValueinClient
with ValueinClient() as c:
    print(c.list_templates())
```

### Statements and screens, every number traced to its filing

```python
from valuein_sdk import ValueinClient

with ValueinClient() as client:  # no token: free sample tier
    fin = client.financials("AAPL")  # income, balance sheet, cash flow as known at as_of
    print(fin.income)
    print(fin.lineage.head())  # each number's fact_id, filing accession and acceptance time

    screen = client.screen("2024-06-28", universe="SP500").where("return_on_equity > 0.15")
    print(screen.top(10, by="gpoa").to_pandas().summary())  # members on that date, delisted included
```

### The main verbs

| You want… | Call | Plan |
|---|---|---|
| Raw SQL over point-in-time views | `client.run_query(sql)`, `client.duckdb()` | all |
| Statements as known on a date | `client.financials("AAPL", freq="FY")` (`"Q"`, `"TTM"`; `.as_filed()`) | all |
| Index members on a past date (delisted included) | `client.universe(dates=[...])`, `client.pit_universe("2022-06-30")` | all |
| Ratios known on those dates | `client.signal_panel(members, ratios=[...])` | all |
| A point-in-time screen | `client.screen("2024-06-28").where("return_on_equity > 0.15")` | all |
| A two-stage DCF with traced inputs | `client.dcf("MSFT", stage1_growth_rate=0.08)` | all |
| Peers and restatements | `client.peers("MSFT", n=5)`, `client.restatements(ticker="MPWR")` | all |
| Mirror or pin the data | `client.sync(path)`, `ValueinClient.from_bundle(path)` | plan-limited |

```python
from valuein_sdk import ValueinClient

client = ValueinClient()  # reads VALUEIN_API_KEY; no key = free sample

# S&P 500 members on a past date, later-removed companies included
members = client.universe(dates=["2022-06-30"])

# Return on equity as it was known on that date
panel = client.signal_panel(members, ratios=["return_on_equity"])
print(panel.head())

# A DCF with your growth assumption; every input traced to its filing
dcf = client.dcf("MSFT", stage1_growth_rate=0.08)
print(dcf.value_per_share, dcf.enterprise_value)

# Numbers a later filing changed, with both filings
print(client.restatements(ticker="MPWR").head())
```

The same client builds point-in-time factor panels from as-filed, point-in-time or restated numbers, traces every cell to its filing, and mirrors or pins a data snapshot: [`docs/SDK_USE_CASES.md`](docs/SDK_USE_CASES.md).

Bring your own prices: join the closes you hold to point-in-time SEC EDGAR filings data, from the SDK or MCP, on any plan: [`docs/BRING_YOUR_OWN_PRICES.md`](docs/BRING_YOUR_OWN_PRICES.md).

Reference: [`docs/QUERY_COOKBOOK.md`](docs/QUERY_COOKBOOK.md) (DuckDB recipes) · [`docs/data_catalog.md`](docs/data_catalog.md) (canonical concepts) · [PyPI README](https://pypi.org/project/valuein-sdk/) (SDK quickstart).

---

## Recipes by role

Every link below points to a runnable script in [`examples/python/`](examples/python/); most pair with a notebook in [`examples/notebooks/`](examples/notebooks/). The Sample tier runs every example except the Institutional smart-money screen — no token, no signup.

| You are a… | Start with | What you'll see |
|---|---|---|
| **Financial analyst** | [`financial_analysis.py`](examples/python/financial_analysis.py) | Revenue trend, margin walk, peer comparison from one ticker |
| **Quant / researcher** | [`pit_factor_dataset.py`](examples/python/pit_factor_dataset.py) | Point-in-time, survivorship-free factor file, ready for your own backtester |
| **Portfolio manager** | [`entity_screening.py`](examples/python/entity_screening.py) | Screen the S&P 500 as it stood on a past date, including later-removed members |
| **Forensic analyst** | [`restatement_radar.py`](examples/python/restatement_radar.py) | Every restated number, how it was disclosed, both filings to verify |
| **Valuation modeler** | [`dcf_inputs.py`](examples/python/dcf_inputs.py) | `client.dcf()`: a two-stage DCF with your assumptions, every input traced to its filing |
| **Auditor / compliance** | [`filing_provenance.py`](examples/python/filing_provenance.py) | Click-through SEC EDGAR links per filing — open the iXBRL viewer on the exact source document behind a number |
| **Data engineer** | [`production_service.py`](examples/python/production_service.py) | Scheduled point-in-time extract to Parquet: limits, logging, exit codes |
| **First-time user** | [`getting_started.py`](examples/python/getting_started.py) | Plan check, ticker → CIK, first fundamentals query |
| **Building an AI agent** | [MCP for AI agents](#mcp-for-ai-agents) | Use natural language — no SDK required |

Run any of them:

```bash
# Sample tier — works without a token
python examples/python/getting_started.py

# Paid tier
VALUEIN_API_KEY=xxx python examples/python/pit_factor_dataset.py
```

---

## Data model

Full schema in [`docs/schema.json`](docs/schema.json) (machine-readable) and [`docs/data_catalog.md`](docs/data_catalog.md) (canonical concept names). Every tier reads the core tables below (including `industry_classification`, the point-in-time SIC classification, `filing_registrant` and `restatement_events`); the Institutional tier adds the smart-money tables (`insider_party` / `insider_filing` / `insider_transaction` / `insider_ownership` / `insider_footnote` / `insider_ownership_purpose` / `institutional_filing` / `institutional_holding` / `institutional_other_manager`) and the Form ADV adviser tables (`investment_adviser`, `investment_adviser_private_fund`). `client.tables()` lists what your plan reads; `curl -s https://data.valuein.biz/v1/sample/manifest.json | jq .schema_version` prints the live schema version.

| Table | What it is | Why it matters |
|---|---|---|
| **`references`** | **Start here.** Flat join of `entity` + `security`. One row per security with `cik`, `is_active`, sector, exchange, FIGI. For membership, JOIN `index_membership` on `cik = cik`. | One scan for cross-company metadata; index membership stays in its own table so historical entry/exit is preserved. |
| `entity` | Company metadata — CIK, name, sector, SIC, status, fiscal year end | The legal entity dimension. |
| `security` | Ticker history (SCD Type 2 with `valid_from` / `valid_to`), with `instrument_class` (common, preferred, depositary, debt, warrant, right, unit, other) read from SEC filings only; NULL when no SEC filing establishes it | Resolve historical tickers, share classes, exchanges; keep only common shares with `instrument_class = 'common'`. |
| `filing` | Filing metadata — `accession_id`, `filing_date`, `report_date`, form type, amendment flag | The "what was filed when" dimension. |
| `fact` | Standardized financial facts — both raw `concept` and canonical `standard_concept` on every row | The numbers. PIT-safe via `accepted_at`. |
| `filing_registrant` | Every registrant of an accession (every tier, sample included) | `filing` keeps one row per `accession_id`, so a combined co-registrant filing appears under one CIK only. Join `filing_registrant` to `filing` on `accession_id` to list a company's filings including the combined ones. |
| `ratio` | Financial ratios per filing; money and per-share ratios carry the filer's reporting `currency` (ISO 4217, never converted) | Skip the SQL — margins, returns, leverage, efficiency pre-calculated. |
| `taxonomy_guide` | The US GAAP taxonomy guide | Definitions for every `standard_concept`. |
| `index_membership` | Index constituents keyed on `cik`, with `effective_date` / `removal_date` half-open windows. **SP500 membership history starts in 1996** — entry/exit spells including long-delisted registrants. Index membership is reconstructed independently by Valuein from SEC filings only; never from an index provider's licensed constituent data. Before about 2007 it holds fewer members than the index had, and fewer than half of each year's members are `confidence='high'`. **RUSSELL1000 goes back to 2000-10-02, RUSSELL2000 and RUSSELL3000 to 2001-04-02** — built from SEC filings only, like every other index (`source` is `fund_filings`, `event_filing`, `rule_calendar`, `succession_config` or `segment_identity`): the portfolio schedules of funds tracking each index and issuers' own filings such as 8-Ks, 10-Ks, 10-Qs, Form 25 / 15 and 8-K12B / 8-K12G3. A fund proxies rather than defines the index, and a change no SEC filing dates to the day is a window (`date_precision` = `window`, bounds in `*_earliest` / `*_latest`), so a join or leave date is only as precise as the interval between filings. No Russell data before those days. `effective_known_on` / `removal_known_on` give the first trading day on or after the SEC acceptance of the filing behind each boundary (after 4 pm New York counts from the next trading day); NULL = no dated SEC filing proves it, so filter on them for a backtest with no look-ahead. **SP400, SP600, SP100, SP1500, DJIA, NASDAQ100, RUSSELLMIDCAP and RUSSELLTOP200** are built the same way from the SEC portfolio filings (N-PORT, N-CSR, N-Q, N-30D) of passive funds tracking each index, with members in every month from their first fund filing (first month with members: DJIA 1999-11, SP400 1999-07, SP600 / SP1500 2000-10, SP100 2001-04, NASDAQ100 2001-06, RUSSELLMIDCAP 2001-10, RUSSELLTOP200 2009-07); SP1500 is the union of SP500, SP400 and SP600, early change dates are windows, and some early year ends hold fewer members than the index size. | Reconstruct the **S&P 500**, another S&P, Dow or Nasdaq-100 index, or a **Russell** index on a historical date. Branch on `confidence` — `medium` means approximate, not authoritative. JOIN `references.cik = index_membership.cik` for company metadata. |
| `industry_classification` | Point-in-time SEC SIC classification: one row per company and SIC spell, with the 4-digit `sic_code` (sub-industry), `sic_industry_group`, `sic_major_group`, `sic_division`, `sector` and `industry`. `valid_from` is the SEC acceptance time of the first filing that showed the code; `valid_to` is exclusive, NULL = current. Taken from the SIC in each filing's SEC header. Every tier, same companies as `references`. No GICS (licensed): 4-digit SIC is the finest level published. | `references.sector` / `industry` / `sic_code` are the **current** values, stamped on all history. For "what industry was this company in on date t", filter `valid_from <= t AND (valid_to IS NULL OR t < valid_to)`. No rows before a company's first evidence. |
| `restatement_events` | Restatement Radar feed — one row per fact a later filing materially changed (original vs current value, delta, `severity`, both accessions for filing lineage) and a `disclosure_class` of `non_reliance`, `amended` or `undisclosed` (every tier, sample included) | Find restated numbers and trace each to the two filings; MCP `list_restatements`. |
| `corporate_action` | Corporate actions read from SEC filings: name and ticker changes, delistings, bankruptcies, completed mergers, splits, cash dividends, spin-offs (one row per event, with `first_known_at` for point-in-time use and the evidence filing; every tier) | Window on `event_date`; check any row against its filing. |
| `fact_quarterly` | Discrete quarters: Q1-Q4 of every fiscal year, the 10-K year split into Q4, one row per filing with `is_latest` (every tier) | TTM sums and seasonality without deriving Q4 yourself. |
| `fact_share_class` | Per-class values a company with several classes of stock reports once per class: earnings per share, weighted-average and outstanding shares, dividends per share, from the SEC Financial Statement Data Sets (every tier) | Class A and Class B EPS side by side, which `fact` (one value per concept and period) cannot hold. Join on `standard_concept`. |
| `fact_segment` | Figures by business segment, region, product and large customer, as filed, from mid 2009, with `split_status` and `is_subtotal` (every tier) | What drives the total. Leave out `is_subtotal` rows and read `split_status` before you add parts: with `ties_with_reconciling` they do not add to the company total. |
| `share_claim` | Who else may get a company's shares, as each filing tags it: stock options, share units, performance awards, warrants, convertible debt and convertible preferred stock, with count, price and remaining years, from mid 2009 (every tier) | The other side of a per-share value. Take one `accession_id` and keep `is_total` rows before you add; an option is not a share, and a claim without a row was not tagged, which is not a zero. |
| `filing_note` | One row per note to the statements, with its title and what changed since the same report a year earlier (`change_type`); the text is not stored (every tier) | Find the notes that changed, then open the filing. |
| `filing_flag` | What the auditor and the cover page say: auditor name and change, control attestation, error correction, amendment reason (every tier) | Who audits a company and when that changed. A missing row is not a "no". |
| `company_statement` | The company's own sentences from its annual report, quoted, keyed on `cik`: business, customers, employees, risks and more, each with its filing (every tier) | Context in the company's words. A topic without a row was not found, which does not mean the report says nothing about it. |
| `price_daily` | Daily closes of stocks, ETFs and funds as traded (never adjusted), from IEX last sales and SEC Fails-to-Deliver files, each close graded A/B/C, with `known_at` for point-in-time use (Benchmark, Pro and Institutional; not the no-token sample). Data provided for free by IEX. By accessing or using IEX Historical Data, you agree to the [IEX Historical Data Terms of Use](https://www.iex.io/legal/hist-data-terms). | Filter `close_grade IN ('A','B')` for backtests; `split_suspect` flags a split, it is never adjusted for. |
| `standard_concept` | The canonical concept catalog itself — names, statements, definitions, review status | The ground truth behind `fact.standard_concept`. |
| `insider_footnote` · `insider_ownership_purpose` · `institutional_other_manager` | **Institutional only** — Form 3/4/5 footnotes (the receipt behind a 10b5-1 plan or a weighted-average price), the verbatim Item 4 "Purpose of Transaction" of a Schedule 13D, and the 13F manager lists | The text behind a transaction, a stake or a combined 13F; join `insider_footnote` and `insider_ownership_purpose` to `insider_filing`, and `institutional_other_manager` to `institutional_filing`, on `accession_id`. |

### Reading the Parquet files directly

Tables are plain Parquet over HTTPS. The free sample needs no token and no file extension; paid tiers send the Bearer token. A request without a token to a paid route redirects (302) to the sample copy.

```bash
# Free sample — no token, no card
curl -sL https://data.valuein.biz/v1/sample/entity -o entity.parquet

# Paid tiers: sp500 | pro | full — the same Bearer token as the SDK, kept here in $VALUEIN_TOKEN
curl -sL -H "Authorization: Bearer $VALUEIN_TOKEN" https://data.valuein.biz/v1/pro/references -o references.parquet

# One company's partition of a large table (10-digit CIK)
curl -sL -H "Authorization: Bearer $VALUEIN_TOKEN" https://data.valuein.biz/v1/pro/fact/0000320193.parquet -o aapl_fact.parquet
```

`https://data.valuein.biz/v1/sample/manifest.json` lists the tables and the schema version of the sample.

### Date columns — which to use when

| Column | Table | Use for |
|---|---|---|
| `report_date` / `period_end` | `filing` / `fact` | Aligning to the fiscal calendar |
| `filing_date` | `filing` | **PIT backtest filter** — when the SEC received it |
| `accepted_at` | `fact`, `filing`, `ratio` (+ smart-money tables) | Millisecond-precision PIT for intraday research |

> For any cross-company backtest, **always** filter by `filing_date <= trade_date`. Filtering by `report_date` introduces look-ahead bias.

### Three patterns that pay off in DuckDB

**1. Start from `references`** (one join for cross-company filters; membership is in `index_membership`):

```sql
SELECT r.symbol, r.name, r.sector
FROM   "references" r
JOIN   index_membership im ON im.cik = r.cik
WHERE  im.index_name = 'SP500'
  AND  im.removal_date IS NULL          -- current member
  AND  r.is_active     = TRUE
  AND  r.is_primary_ticker = TRUE    -- one row per company, not per security
  AND  r.sector ILIKE '%technology%'
```

**2. `LATERAL` for the latest filing per company** (an excerpt: add this join to pattern 1's query, which defines `r`):

```sql
JOIN LATERAL (
    SELECT accession_id, filing_date FROM filing
    WHERE  entity_id = r.cik AND form_type = '10-K'
    ORDER  BY filing_date DESC LIMIT 1
) f ON TRUE
```

**3. Pivot multiple concepts in one `fact` scan:**

```sql
SELECT
    accession_id,
    period_end,
    MAX(CASE WHEN standard_concept = 'TotalRevenue' THEN numeric_value END) AS revenue,
    MAX(CASE WHEN standard_concept = 'ParentEquity' THEN numeric_value END) AS equity
FROM   fact
WHERE  standard_concept IN ('TotalRevenue', 'ParentEquity')
  AND  fiscal_period = 'FY'
  AND  priority      = 1                -- the filing's own row for the line
GROUP  BY accession_id, period_end      -- a 10-K repeats earlier years
```

> One filing can tag the same line twice (all revenue, and revenue from contracts only). `priority = 1` is the one row chosen for the line, so a query on `standard_concept` should always filter it.

> Quarterly cash flows: Q2/Q3 10-Qs report YTD; `derived_quarterly_value` isolates the single quarter, and on a 10-K's year row it is the fourth quarter ([cookbook recipe 5](docs/QUERY_COOKBOOK.md#5-cash-flow-coalesce-for-ytd--quarterly)). CAPEX sign varies by filer — always `ABS(capex)`.

The full cookbook — recipes, anti-patterns, an end-to-end factor screen — lives in [`docs/QUERY_COOKBOOK.md`](docs/QUERY_COOKBOOK.md).

### Canonical concept names

Query `fact.standard_concept` with canonical names like `'TotalRevenue'`, `'NetIncome'`, `'OperatingCashFlow'`, `'CAPEX'`, `'ParentEquity'` — **not** raw XBRL tags (`'Revenues'`, `'NetIncomeLoss'`, `'Assets'`). The full list lives in [`docs/data_catalog.md`](docs/data_catalog.md) and the machine-readable form is in [`docs/data_catalog.json`](docs/data_catalog.json).

---

## MCP for AI agents

Valuein ships a remote, protocol-native Model Context Protocol server so any MCP-capable agent (Claude, Copilot, ChatGPT, Cursor, custom) can answer fundamentals questions — and keep persistent, auditable research state — without writing code.

- **Endpoints:** three public ones, each a different surface:
  - `https://mcp.valuein.biz/mcp`: the full catalog; your plan decides the data. The only endpoint that offers agent payments (MPP).
  - `https://mcp.valuein.biz/research/mcp`: read-only research tools, no sign-in needed (sign-in optional), no payments. The surface listed in AI app directories.
  - `https://mcp.valuein.biz/workspace/mcp`: the data tools plus your Workspace (watchlists, signals, reports, agents); sign-in required.
- **Transport:** Streamable HTTP, stateless; MCP spec 2025-11-25 and 2026-07-28 clients are both served
- **Auth:** `Authorization: Bearer <your_api_token>` (same token as the SDK and bulk-data API), or sign in with OAuth: connect with no header and the client discovers the server's OAuth metadata and sends you to the valuein.biz login; the token it gets works only on the endpoint you connected. With no token at all, `/mcp` serves the free sample and `/research/mcp` its read-only tools.
- **Manifest:** [`server.json`](server.json) — published to [registry.modelcontextprotocol.io](https://registry.modelcontextprotocol.io) as `biz.valuein/mcp`
- **Reference:** [`docs/MCP_TOOLS.md`](docs/MCP_TOOLS.md) — every tool, every input, every tier gate, and how errors and paged results read (generated from the live manifest)

### Tools

<!-- GEN:mcp-summary -->
The server exposes **113 live tools**, plus **31 guided prompts** (two flagship cross-persona briefs — `equity_research_brief` and `screen_and_shortlist` — plus specialised chains for analyst, PM, quant, ratio, smart-money, and workflow personas) and **7 data resources** (`schema://{table}`, `reference://sp500`, `pricing://current`). Tier gating happens at the data layer — the free Sample (no token, the most recent 5 fiscal years) and Benchmark (every S&P 500 member since 1996, former members included, history from 1993) tiers see their slices; Pro sees 17,000+ active and delisted companies with statements in a 15-year point-in-time window (2011 → present);
Institutional unlocks the smart-money tools (insider transactions on Forms 3 / 4 / 5 / 144 + institutional ownership on Forms 13F / 13D / 13G), Form ADV, unlimited history back to 1993 across 31,000+ companies and filing-event webhooks, for single-seat internal use. Enterprise (a firm licence by Enterprise Agreement, with analyst seats included and unlimited agents for internal use) adds firm-wide use and, where the Order Form says so, display in your own products and client deliverables with attribution. Redistribution, resale and white-label need a separate Redistribution Licence, which no plan includes.
<!-- /GEN:mcp-summary -->

**Discovery & schema**

| Tool | What it does |
|---|---|
| `search_companies` | Look up tickers, names, CIKs; filter by sector, S&P 500, active status |
| `describe_schema` | Return columns, types, and descriptions for any table |
| `get_pit_universe` | Survivorship-free membership (S&P 500, Russell 1000 / 2000 / 3000, a sector, or the whole universe) on any historical `as_of_date`, paged |

**Fundamentals & ratios**

| Tool | What it does |
|---|---|
| `get_company_fundamentals` | Income statement, balance sheet, cash flow per ticker per period |
| `get_financial_ratios` | Margins, returns, leverage, efficiency, FCF yield (per category) |
| `get_valuation_metrics` | What a company trades at, plus parameter-free reference points; intrinsic value comes from `compute_dcf` with assumptions you state |
| `get_capital_allocation_profile` | CapEx intensity, buyback yield, dividend history |

**Filings & lineage**

| Tool | What it does |
|---|---|
| `get_sec_filing_links` | Direct EDGAR URLs for 10-K / 10-Q / 8-K / 20-F / 40-F |
| `verify_fact_lineage` | Trace any number back to the exact filing + accession ID it came from |

**Comparison & analytics**

| Tool | What it does |
|---|---|
| `compare_periods` | Side-by-side comparison across periods with material-change flags |
| `get_peer_comparables` | Peer set + comparable metrics by sector |
| `screen_universe` | Multi-factor screen across the universe |

**Bulk data**

| Tool | What it does |
|---|---|
| `get_compute_ready_stream` | Issue signed, expiring download URLs for direct Parquet streaming (skip the gateway) |

**Smart money — Institutional tier and above**

The smart-money bundle replaces Bloomberg's INSIDER\<GO\> / OWNER\<GO\> / HDS\<GO\> screens with a single Valuein token. Each tool reads a per-CIK Parquet partition and returns structured rows with the `lineage` envelope for one-click SEC verification.

| Tool | What it does |
|---|---|
| `get_insider_transactions` | Form 3 / 4 / 5 / 144 line items per issuer — joined to insider_party for name + role |
| `get_institutional_holdings` | Form 13F top holders for one issuer with HHI concentration + 13F-lag staleness flag |
| `get_manager_portfolio` | Form 13F filer's full portfolio with QoQ deltas (new / increased / decreased / exited) |
| `get_blockholders` | SC 13D / 13G with the first-class `going_active` flag (13G→13D = control-change signal) |
| `get_insider_sentiment` · `get_top_holders` · `get_smart_money_flow` | Aggregated insider buy/sell signal, largest holders, and net institutional flow per issuer |

**Persistent, agent-agnostic research state (all MCP clients)**

Research objects live server-side, keyed to your token — save from one AI client, read from another, score later.

| Family | Tools (representative) | What it does |
|---|---|---|
| Watchlists & signals | `save_watchlist`, `create_signal`, `list_signal_inbox` | Standing monitors on fundamental changes and filings — delivered to email, webhook, dashboard inbox, or an `agent_run` that fires a standing agent team |
| Reports | `create_report`, `render_report`, `save_freeform_report` | Durable, versioned research artifacts with branded md/docx export |
| Deferral & rules | `schedule_task`, `create_rule`, `test_rule` | "Re-check AAPL margins in 30 days" → a real scheduled re-run; trigger→action rules (signal fired, inbox item, task wake, schedule tick) |
| Approvals (HOTL) | `stage_action`, `list_pending_approvals` | Mutating/destructive actions stage for a person's approval in the Valuein Workspace, with an immutable audit entry; no MCP client can approve one |
| Backtesting | `run_backtest`, `get_pit_valuation_ratios` | Small, bounded point-in-time factor checks and point-in-time TTM financials (no price-based multiple) |
| Briefing | `get_morning_brief`, `list_agent_runs` | Read your daily brief and managed-run history from any MCP client |

**Public publishing — free reputation building (any signed-in plan)**

Publish your saved research to a public `@handle` profile — free to build a public track record and reputation. Reports become a shareable `/r/[slug]` page discoverable via keyword catalog search (no semantic search yet). This is publishing, not selling.

| Tool | What it does |
|---|---|
| `publish_report` | Publish a saved report to your public profile (`@handle`) as a shareable `/r/[slug]` page |
| `unpublish_report` | Take a previously published report private again |
| `search_reports` | Search the public report catalog by ticker, author, or keyword (keyword catalog search) |

### Install in your client

Every snippet below points at the full endpoint, `https://mcp.valuein.biz/mcp`. With no token it serves the free sample; add your token (`Authorization: Bearer <token>`) to read your plan's data, or connect `https://mcp.valuein.biz/research/mcp` for the read-only research tools with optional sign-in.

[![Add to Cursor](https://cursor.com/deeplink/mcp-install-dark.svg)](https://cursor.com/en/install-mcp?name=valuein&config=eyJ1cmwiOiJodHRwczovL21jcC52YWx1ZWluLmJpei9tY3AifQ%3D%3D)
[![Install in VS Code](https://img.shields.io/badge/VS_Code-Install_Server-0098FF?style=flat-square&logo=visualstudiocode&logoColor=white)](https://vscode.dev/redirect?url=vscode%3Amcp%2Finstall%3F%257B%2522name%2522%253A%2522valuein%2522%252C%2522type%2522%253A%2522http%2522%252C%2522url%2522%253A%2522https%253A%252F%252Fmcp.valuein.biz%252Fmcp%2522%257D)

**Claude (claude.ai and Claude Desktop).** Customize → Connectors → **+ Add** → **Add custom connector**, paste `https://mcp.valuein.biz/mcp` (or `/research/mcp`), and sign in with your Valuein account when asked. A free Claude plan gets one custom connector.

**Claude Code.**

```bash
claude mcp add --transport http valuein https://mcp.valuein.biz/mcp
# with your token:
claude mcp add --transport http valuein https://mcp.valuein.biz/mcp \
  --header "Authorization: Bearer $VALUEIN_API_KEY"
```

**Claude Desktop config file (to use a token instead of signing in).** The file starts local servers only, so the `mcp-remote` bridge (needs Node.js) connects it to the hosted endpoint. Settings → Developer → Edit Config opens `claude_desktop_config.json`; restart Claude Desktop after saving.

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

**Cursor.** The **Add to Cursor** button above, or open this deeplink (its `config` is the base64 of `{"url":"https://mcp.valuein.biz/mcp"}`):

```text
cursor://anysphere.cursor-deeplink/mcp/install?name=valuein&config=eyJ1cmwiOiJodHRwczovL21jcC52YWx1ZWluLmJpei9tY3AifQ==
```

**VS Code (GitHub Copilot).** The **Install in VS Code** button above, the install link `vscode:mcp/install?%7B%22name%22%3A%22valuein%22%2C%22type%22%3A%22http%22%2C%22url%22%3A%22https%3A%2F%2Fmcp.valuein.biz%2Fmcp%22%7D`, or `.vscode/mcp.json`:

```json
{
  "servers": {
    "valuein": { "type": "http", "url": "https://mcp.valuein.biz/mcp" }
  }
}
```

**Windsurf.** Open `mcp_config.json` from Cascade's MCP settings (on most installs `~/.codeium/windsurf/mcp_config.json`) and add the server; leave out `headers` for the free sample:

```json
{
  "mcpServers": {
    "valuein": {
      "serverUrl": "https://mcp.valuein.biz/mcp",
      "headers": { "Authorization": "Bearer ${env:VALUEIN_API_KEY}" }
    }
  }
}
```

**LangChain** (`pip install langchain-mcp-adapters`):

```python
import asyncio

from langchain_mcp_adapters.client import MultiServerMCPClient


async def main() -> None:
    client = MultiServerMCPClient(
        {
            "valuein": {
                "transport": "http",  # "streamable_http" is the same transport
                "url": "https://mcp.valuein.biz/mcp",
                # "headers": {"Authorization": "Bearer YOUR_VALUEIN_API_KEY"},
            }
        }
    )
    tools = await client.get_tools()
    print([tool.name for tool in tools])


asyncio.run(main())
```

**LlamaIndex** (`pip install llama-index-tools-mcp`):

```python
import asyncio

from llama_index.tools.mcp import BasicMCPClient, McpToolSpec


async def main() -> None:
    # An http(s) URL that does not end in /sse is spoken to over Streamable HTTP.
    client = BasicMCPClient("https://mcp.valuein.biz/mcp")
    tools = await McpToolSpec(client=client).to_tool_list_async()
    print([tool.metadata.name for tool in tools])


asyncio.run(main())
```

The same URL and Bearer token work in any MCP client that speaks Streamable HTTP remotes, including ChatGPT and your own LangGraph or CrewAI agent.

---

## Examples in this repository

Every script and notebook works against the SDK published on PyPI. The Sample tier runs without a token; add `VALUEIN_API_KEY` to use a paid tier.

The full learning path, with who each item is for and the plan it needs: [`examples/README.md`](examples/README.md).

### Python scripts ([`examples/python/`](examples/python/))

| Script | Level | What it shows |
|---|---|---|
| [`getting_started.py`](examples/python/getting_started.py) | Beginner | Plan, snapshot, ticker → CIK, annual revenue and net income |
| [`financial_analysis.py`](examples/python/financial_analysis.py) | Beginner | Income statement and margins, single-quarter cash flow, peer ratios |
| [`pit_backtest.py`](examples/python/pit_backtest.py) | Intermediate | The same query at two `as_of` dates gives two answers (a real restatement) |
| [`entity_screening.py`](examples/python/entity_screening.py) | Intermediate | Screen the S&P 500 as it stood on a past date |
| [`pit_factor_dataset.py`](examples/python/pit_factor_dataset.py) | Advanced | Point-in-time, survivorship-free factor file to Parquet and CSV |
| [`restatement_radar.py`](examples/python/restatement_radar.py) | Intermediate | Disclosure mix, one verified revision, recent Item 4.02 revisions |
| [`smart_money_screen.py`](examples/python/smart_money_screen.py) | Intermediate | Insider trades, 13F holders, blockholders (Institutional) |
| [`filing_provenance.py`](examples/python/filing_provenance.py) | Beginner | A number, its recomputed `fact_id`, and links to its SEC filing |
| [`dcf_inputs.py`](examples/python/dcf_inputs.py) | Intermediate | `client.dcf()` with traced inputs and value per share |
| [`production_service.py`](examples/python/production_service.py) | Advanced | Scheduled point-in-time extract to Parquet with limits, logging, exit codes |
| [`agent_buys_its_own_data.py`](examples/python/agent_buys_its_own_data.py) | Advanced | An agent discovers the payment rail and reads a live quote for a data pass |

### Jupyter notebooks ([`examples/notebooks/`](examples/notebooks/))

Executed on the free sample tier and committed with their output.

| Notebook | Open in Colab |
|---|---|
| [Quickstart](examples/notebooks/01_quickstart.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/01_quickstart.ipynb) |
| [Fundamentals as of a date](examples/notebooks/02_fundamentals_as_of_a_date.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/02_fundamentals_as_of_a_date.ipynb) |
| [Survivorship-free screening](examples/notebooks/03_survivorship_free_screening.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/03_survivorship_free_screening.ipynb) |
| [Restatements](examples/notebooks/06_restatements.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/06_restatements.ipynb) |
| [Smart money (Institutional)](examples/notebooks/07_smart_money.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/07_smart_money.ipynb) |
| [Verify a number](examples/notebooks/08_verify_a_number.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/08_verify_a_number.ipynb) |
| [Use it from an AI assistant](examples/notebooks/09_ai_assistant.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/09_ai_assistant.ipynb) |
| [DCF valuation](examples/notebooks/10_dcf_valuation.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/10_dcf_valuation.ipynb) |
| [Piotroski F-score screen](examples/notebooks/11_piotroski_screen.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/11_piotroski_screen.ipynb) |
| [Earnings quality](examples/notebooks/12_earnings_quality.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/12_earnings_quality.ipynb) |
| [Sector comparison](examples/notebooks/13_sector_comparison.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/13_sector_comparison.ipynb) |
| [Capital allocation](examples/notebooks/15_capital_allocation.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/15_capital_allocation.ipynb) |
| [Filing delay](examples/notebooks/16_filing_delay.ipynb) | [![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/valuein/valuein/blob/main/examples/notebooks/16_filing_delay.ipynb) |

---

## Documentation

Everything in [`docs/`](docs/) is kept in sync with the production data and the SDK on PyPI.

| Document | What's in it |
|---|---|
| [`docs/WORKSPACE_GUIDE.md`](docs/WORKSPACE_GUIDE.md) | Workspace welcome guide — 15-minute setup + daily/weekly/monthly playbooks per role (analyst, PM, quant, creator) |
| [`docs/METHODOLOGY.md`](docs/METHODOLOGY.md) | Sourcing, PIT architecture, restatement handling, XBRL normalization, the DCF model |
| [`docs/accuracy/`](docs/accuracy/) | **Accuracy** — the measured score ([`baseline.json`](docs/accuracy/baseline.json)), what it means and leaves out, and a [DuckDB script](docs/accuracy/README.md#test-the-data-yourself) that tests the standard accounting equations on the free sample |
| [`docs/QUERY_COOKBOOK.md`](docs/QUERY_COOKBOOK.md) | Copy-pasteable DuckDB recipes — `LATERAL`, pivots, PIT, factor screens |
| [`docs/SDK_USE_CASES.md`](docs/SDK_USE_CASES.md) | The most common SDK use cases, easiest → advanced, each linked to a notebook executed on the free tier |
| [`docs/BRING_YOUR_OWN_PRICES.md`](docs/BRING_YOUR_OWN_PRICES.md) | Multiples on the prices you hold, joined to point-in-time SEC EDGAR filings data (SDK and MCP) |
| [`docs/MCP_TOOLS.md`](docs/MCP_TOOLS.md) | Reference for every MCP tool — inputs, output fields, tier gates, errors and paging (generated from the live manifest) |
| [`docs/data_catalog.md`](docs/data_catalog.md) | Canonical `standard_concept` names and definitions |
| [`docs/DATA_CATALOG.xlsx`](docs/DATA_CATALOG.xlsx) | Same catalog as a workbook — columns, types, sample values |
| [`docs/data_catalog.json`](docs/data_catalog.json) | Machine-readable catalog (used by SDK metadata + docs sites) |
| [`docs/schema.json`](docs/schema.json) | Machine-readable table + column schema |
| [`docs/COMPLIANCE_AND_DDQ.md`](docs/COMPLIANCE_AND_DDQ.md) | Data provenance, MNPI policy, PIT integrity, security, SLA summary |
| [`docs/COMPLIANCE_AND_DDQ.md`](docs/COMPLIANCE_AND_DDQ.md) | Due diligence answers: sourcing, point-in-time integrity, service levels (no uptime SLA) |

---

## Support & community

GitHub Issues is the primary support channel. Use the right template — it routes correctly and gets faster triage.

| I want to… | Open |
|---|---|
| Report incorrect or suspicious data | [Data Quality Report](https://github.com/valuein/valuein/issues/new?template=01_data_quality_report.yml) |
| Request a feature, concept, or dataset | [Feature Request](https://github.com/valuein/valuein/issues/new?template=02_feature_request.yml) |
| Report an outage or degraded service | [Service Outage](https://github.com/valuein/valuein/issues/new?template=03_service_outage.yml) |
| Ask a general question | [Q&A](https://github.com/valuein/valuein/issues/new?template=04_general_question.yml) |
| Report a security issue privately | See [`SECURITY.md`](SECURITY.md) |
| Get general help | See [`SUPPORT.md`](SUPPORT.md) |

For private or contractual matters (DPAs, procurement, DDQs, enterprise SLAs): **[support@valuein.biz](mailto:support@valuein.biz)**.

Contributions — examples, notebook improvements, documentation fixes, query recipes — are very welcome. See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the workflow and [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) for community standards.

---

## Trademarks

Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider.

## License & disclosure

The code and documentation in this repository are licensed under [Apache 2.0](LICENSE). See [NOTICE](NOTICE) for attribution.

Valuein data, in every tier including the free sample, is licensed separately under the [Valuein Data Licence](https://valuein.biz/terms#data-licence): internal use and research, small excerpts with credit; redistribution and resale need a separate Redistribution Licence, and model training a signed agreement that expressly permits it.

This repository is provided for research and educational purposes. **It is not investment advice.** No warranty of fitness for any particular trading, investment, or regulatory purpose is implied.
