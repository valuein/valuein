<div align="center">

<a href="https://valuein.biz">
  <img src="https://valuein.biz/valuein/colored_full_logo.png" alt="Valuein" width="140" />
</a>

# Workspace Welcome Guide

**Your SEC research desk, run by an AI analyst.**

Point-in-time financial facts · every SEC-reporting US company, active and delisted · full EDGAR history · zero survivorship bias

[![Open the Workspace](https://img.shields.io/badge/Open-valuein.biz%2Fworkspace-2563EB?style=flat)](https://valuein.biz/workspace)
[![Read online](https://img.shields.io/badge/Read_online-valuein.biz%2Ftry--workspace-7C3AED?style=flat)](https://valuein.biz/try-workspace)
[![MCP](https://img.shields.io/badge/MCP-mcp.valuein.biz-1E293B?style=flat)](https://mcp.valuein.biz/mcp)
[![Pricing](https://img.shields.io/badge/Pricing-valuein.biz%2Fpricing-16A34A?style=flat)](https://valuein.biz/pricing)

<br/>

<img src="https://valuein.biz/valuein/LinkedIn_Cover.png" alt="Valuein — SEC EDGAR fundamentals for analysts, quants, and AI agents" width="820" />

</div>

---

> **Point-in-time financial facts for every SEC-reporting US company (full EDGAR history, zero survivorship bias) — wired into a chat-first workspace with the full Valuein MCP tool set and an analyst method you can run on any company.**

This is a simple, cadence-based setup so the Workspace earns its keep in your *daily, weekly, and monthly* routine within the first week.

Read the **15-minute setup** first. Then jump to the **one persona that matches you** (Analyst, PM, Quant, or Creator). Everything else is reference.

> 📖 **Prefer it interactive?** This guide is live at **[valuein.biz/try-workspace](https://valuein.biz/try-workspace)** with a role selector.

---

## 1. What the Workspace actually is

The Workspace is the authenticated product at **[valuein.biz/workspace](https://valuein.biz/workspace)**. It is *chat-first* — you talk to Valuein AI (paid from your balance) or to your own LLM key (Claude or GPT, zero retention) and it has Valuein's entire data layer wired in behind it.

Four things live here, and they reinforce each other:

| Building block | What it is | The job it does for you |
|---|---|---|
| **Chat** | Valuein AI or your own LLM key, with the full Valuein tool catalog and its playbooks | Ask anything about any US public company; get cited, point-in-time answers |
| **Watchlists** | Named ticker lists (≤500 tickers + a criteria note) | The universe everything else points at — coverage, portfolio, pipeline |
| **Signals → Inbox** | Rules on filings, ratios, or watchlist changes | Passive monitoring so you never miss an 8-K or a covenant trip |
| **Reports** | Editable research artifacts → shareable at `/r/[slug]` | Your deliverable + your public, SEO-indexed credibility |

Plus four data channels behind **one Bearer token**: the in-app chat, the **MCP server** (Claude Desktop / Cursor / Codex), the **Python SDK**, and the **Bulk Data API**. Connect once, use everywhere.

> **Mental model:** Watchlists define *what* you watch. Signals tell you *when something changed*. Chat + Playbooks do *the analysis*. Reports are *what you ship*. Publishing reports builds *reputation*.

---

## 2. The 15-minute setup (do this first)

A checklist that takes you from zero to first real value. Tick these in order.

- [ ] **1. Sign in & pick a handle** (`/onboarding`). This is your public identity (`valuein.biz/@yourhandle`). One-time, required before you can publish.
- [ ] **2. Paste your LLM key into chat** (`/workspace`). Claude (`sk-ant-…`), OpenAI (`sk-…`), or OpenRouter (`sk-or-…`). It's sealed with AES-GCM in a 24-hour httpOnly cookie, plus an encrypted vault so your scheduled agents can still run while you're away. Uncheck one box for strict zero-retention (cookie only, wiped on disconnect). Either way it is never sent to anyone but your provider and never used to train anything of ours.
- [ ] **3. Run your first query.** Paste this into chat:
  > *"Give me a quick equity research brief on NVDA — fundamentals, valuation, and the one thing a skeptic would flag."*
  The tool for this is the company brief pack (`get_company_brief_pack`): one call returns the sourced figures, so the answer comes back cited and point-in-time.
- [ ] **4. Create your first watchlist** (`/workspace/watchlists/new`). Paste 5–20 tickers you actually care about. Add a one-line criteria note (e.g. *"core coverage — quality compounders"*). This becomes the spine of your daily routine.
- [ ] **5. Set one signal** (`/workspace/signals/new`). Pick **Watchlist change** → your new watchlist → **Dashboard** channel. Now any 8-K/10-Q/10-K from those names lands in your Inbox. Hit **Send test fire** to confirm it works.
- [ ] **6. Connect your desktop AI** (`/account/settings/api`). Copy the Claude Desktop / Cursor / Codex config (your token is pre-filled), paste it, restart the app, hit **Test connection**. Now Valuein is in the tool you already use all day.

**You're live.** Steps 1–3 are the "aha" (cited data in your chat). Steps 4–5 turn it into a *system* that works while you sleep. Step 6 meets you where you already work.

---

## 3. Pick your playbook

Find the persona closest to you and follow its **Setup → Daily → Weekly → Monthly**. Each routine gives a prompt to copy and names the tool or skill behind it (all of them are in §6). Ask in plain words, in the in-app chat or from Claude Desktop/Cursor once connected.

---

### 3A. Equity Analyst

*(sell-side/buy-side analyst, RIA, research-led investor — your job is coverage, earnings, and memos.)*

**One-time setup**
- Watchlist **"Coverage"** — every name you cover (criteria: *"active coverage list"*).
- Watchlist **"Earnings — this quarter"** — names reporting in the next ~6 weeks.
- Signal: **Filing event** on Coverage tickers, form types `8-K, 10-Q, 10-K` → **Dashboard** (and **Email** for your top 5 names).

**Daily (5–10 min)**
- Check the **Inbox** — new filings on your coverage.
- For anything that moved: *"Summarize the 8-K [TICKER] just filed and tell me what changed versus its last filing."*
- Quick fundamental pulls in chat as questions come up — every answer is cited to the filing.

**Weekly (30–60 min)**
- *"Write an equity research report on [TICKER]"* (**`valuein_analyst`**) for the 1–2 names most in focus → save as a Report.
- After a company files: *"Review the 10-Q [TICKER] just filed: what changed, what was restated, which flags fired."* (**`get_filing_review_pack`**)
- *"Compare [TICKER] with its closest peers on margins, returns and leverage."* (**`get_peer_comparables`**) to pressure-test a contested name.
- **Publish one report** publicly (see §4) — your weekly credibility deposit.

**Monthly (deep work)**
- **`business_quality`** — margins and returns through a downturn, against peers, on a core holding.
- **`capital_allocation_dividends`** — is management actually creating value with retained earnings?
- *"Which of my Coverage names restated a figure since last month?"* (**`list_restatements`**) — catch 10-K/A and 10-Q/A amendments.

**Upgrade path:** DCF, three-statement projection, LBO and forensic audit already run on the free Benchmark tier. **Pro** unlocks the full active + delisted US universe (cover anything, not just S&P 500), your public analyst profile, and one-click **XLSX/DOCX deliverables** (DCF, comps and LBO workbooks; Word research briefs) for client and IC work. **Institutional** adds the smart-money layer, filing-event webhooks and full history back to 1993.

---

### 3B. Portfolio Manager

*(your job is idea generation, position monitoring, and risk-sized conviction.)*

**One-time setup**
- Watchlist **"Portfolio"** — current positions (criteria: *"live book"*).
- Watchlist **"Pipeline"** — researched candidates not yet sized.
- Signals: **Watchlist change** on Portfolio → Dashboard; plus **Ratio threshold** signals on your levered names (e.g. `net_debt_to_ebitda > 4`, `interest_coverage < 2`) → Email.

**Daily (5 min)**
- *"What changed since yesterday on my Portfolio watchlist?"* (**`get_morning_brief`**) New filings and fired signals, before the open.
- Clear the **Inbox**.

**Weekly (45 min)**
- *"Screen the S&P 500 industrials for quality and give me a top-10 shortlist."* (**`screen_universe`**) Take the best candidates straight into a research report.
- **`business_quality`** and **`forensic_flags`** on any new position before sizing: leverage, returns, and which earnings-quality flags fired.
- *(Institutional)* *"Who is buying and selling my Portfolio names?"* (**`get_ownership_pack`**) → large holders, insider clusters, activist filings.

**Monthly**
- **`capital_allocation_dividends`** on the names you're adding to.
- Trim/rotate the **Pipeline** watchlist and refresh convictions.

**Upgrade path:** **Institutional** unlocks the full **smart-money layer** — insider transactions (Forms 3/4/5/144), 13F manager portfolios + QoQ deltas, 13D/13G blockholders with going-active flags, and a composite smart-money flow score. Plus filing-event **webhooks** and priority data freshness.

---

### 3C. Quant Researcher

*(your job is factors, backtests, and signals — and you want bulk data, not a UI.)*

**One-time setup**
- Connect the **MCP** and grab your Bearer token from `/account/settings/api` for the **Python SDK** (`pip install "valuein-sdk>=1.0.0"`).
- One watchlist per factor sleeve if you want to monitor live screens.

**Working loop (continuous)**
- **`point_in_time_research`** → *"Set up a survivorship-free backtest from 2010-01-01 to 2024-12-31."* The rules that keep it honest: one as-of date everywhere, acceptance-time filters, CIK keys.
- **`get_pit_universe`** → reconstructed index/sector membership on any historical date (no lookahead); its `pit_safe` flag says whether every matched date is high confidence.
- **`get_compute_ready_stream`** → presigned Parquet URLs for `fact`, `ratio`, `filing`, `references`, `index_membership` → stream into the SDK's out-of-core DuckDB.
- **`screen_universe`** then **`forensic_audit`** → a shortlist of the top N candidates, ready for a research report.

**Why it matters here:** every PIT-tabled value is filtered at `as_of` — no survivorship bias, no restatement leakage. That's the difference between a backtest you can trust and one you can't.

**Upgrade path:** **Pro** unlocks the full universe and the in-server `run_backtest`; **Institutional** adds the smart-money tables for ownership-based factors.

---

### 3D. Creator / Financial Influencer

*(your job is to publish credible research, grow an audience, and build a reputation that compounds.)*

This is the highest-leverage path — your published work becomes an SEO/AEO-indexed landing page that funnels *your* audience back to your profile.

**One-time setup**
- Complete your **public profile** (`/account/settings/profile`): display name, bio, avatar, cover image, and flip **Make profile public** ON. Your page is `valuein.biz/@yourhandle`.
- Decide your beat (a sector, a style, a theme) and build a watchlist for it.

**The publishing flywheel (weekly rhythm)**
1. **Pick the question** → a name on your beat and the question your audience is asking about it.
2. **Build the case** → *"Write an equity research report on [TICKER]"* in chat → save as a **Report**.
3. **Polish** → edit in the report editor (`/workspace/reports/[id]`), autosave on.
4. **Publish** → **Share** → visibility **Public** → set your byline display name → you get `valuein.biz/r/[slug]` with Article JSON-LD + clickable SEC EDGAR citations baked in.
5. **Distribute** → drop the link on LinkedIn/X/Substack. Every citation is verifiable, which is the whole pitch.
6. **Compound** → every published report stays on your `@handle` profile with its citations, so your record of work builds up in one public place.

**Why creators win here:** every figure in a published report links to its SEC filing, so a reader can check your work, and every report is a citation-rich page that AI search engines (Perplexity, SearchGPT, Claude) can cite. Your distribution becomes your top-of-funnel, and Valuein's data becomes your credibility.

**Upgrade path:** **Pro** unlocks the public profile and the full universe to cover anything your audience asks about.

---

## 4. The publishing flywheel in detail (everyone should do this)

Publishing isn't just for creators — it's how *any* user turns work into reputation, and it's the engine of the whole platform. The flow:

```
Pick a question → research it (Playbook → Report)
   → edit → Share (public) → valuein.biz/r/[slug]  ──┐
                                                       │ SEO / AEO indexed
   your profile collects every report  ◄───────────────┘ citation-rich article
                                                       │
   readers discover it via /research + your profile ◄──┘
```

**Share visibility — pick deliberately:**

| Visibility | Who can see it | Indexed by search/AI? | Use it for |
|---|---|---|---|
| **Private** | Only you | No | Drafts, internal work |
| **Unlisted** | Anyone with the link | No (noindex) | Sharing with a client/colleague |
| **Public** | Everyone, on your profile + the public research catalog | **Yes** | Building audience + reputation |

Slugs are stable; if you rotate one, the old link 410s gracefully for 30 days. View counts and a per-view audit log are tracked. Owners can purge the edge cache on demand.

---

## 5. Tier guide — what each tier *removes* (not "more data")

Each tier is designed to remove a *different* buyer objection, not slide a "more data" lever.

| | **Sample** | **Benchmark** (free) | **Pro** | **Institutional** | **Enterprise** |
|---|---|---|---|---|---|
| **Price** | Free, no signup | Free, register | Paid | Paid | Custom |
| **Universe** | S&P 500 members, former included | S&P 500 members, former included | **Full US + foreign issuers (20-F, 40-F), delisted included** | Full US + foreign issuers | Contract |
| **History** | Recent fiscal years + YTD | Full history | Rolling window | Full history | Contract |
| **Workspace + playbooks** | — | ✓ | ✓ | ✓ | ✓ |
| **AI chat (Valuein AI or your own key)** | — | ✓ | ✓ | ✓ | ✓ |
| **Watchlists / Signals / Reports** | — | ✓ | ✓ | ✓ | ✓ |
| **Public profile** | — | — | ✓ | ✓ | ✓ |
| **DCF · three-statement · LBO · forensic audit** | — | ✓ | ✓ | ✓ | ✓ |
| **XLSX/DOCX deliverables (DCF, comps, LBO, research brief)** | — | — | ✓ | ✓ | ✓ |
| **Smart-money (insider + 13F + 13D/G)** | — | — | — | ✓ | ✓ |
| **Webhooks · priority freshness** | — | — | — | ✓ | ✓ |
| **Service levels** | — | — | — | — | In your Enterprise agreement |
| **Seats** | — | 1 | 1 | 1 | Analyst seats included by firm size; agents unlimited (Enterprise Agreement) |
| **Display in own products · client deliverables (with attribution)** | — | — | — | — | Where the Order Form says so |
| **Redistribution · resale · white-label** | — | — | — | — | — (separate Redistribution Licence) |

See **[full pricing](https://valuein.biz/pricing)** for the complete breakdown; each tool's minimum plan is `min_plan` in `https://mcp.valuein.biz/manifest.json`; prices, universe sizes and history windows are also served live: `curl -s https://data.valuein.biz/v1/plans | jq '.plans[] | {displayName, priceUsd, universeSize, earliestYear}'`.

---

## 6. Reference — the full toolkit

### Playbooks (how to do the work)

**The Analyst**
- **`valuein_analyst`** — a sourced report on one filing or one company, step by step: which tools to call, which sections to write, how to cite. A person signs it off.

**Five skills** — how to judge what the tools return. Each takes an optional ticker.
- **`forensic_flags`** — read earnings-quality flags and restatements without turning them into a verdict.
- **`valuation_discipline`** — labelled assumptions, a terminal value kept in check, and what the price already expects.
- **`capital_allocation_dividends`** — what management did with the cash, and whether the dividend is covered.
- **`business_quality`** — margins and returns through a downturn, against peers.
- **`point_in_time_research`** — screens and backtests with no look-ahead and no survivorship bias.

**Three packs** — one call each, for the figures to start from: `get_company_brief_pack`, `get_filing_review_pack` and `get_ownership_pack`*.

An older playbook name still answers: it says which skill, pack or tool replaced it.

*\* Ownership data needs the Institutional tier.*

### Key tools (behind chat + MCP)

- **Data:** `get_company_fundamentals`, `get_financial_ratios`, `get_valuation_metrics`, `get_capital_allocation_profile`, `compare_periods`, `get_earnings_signals`, `get_sec_filing_links`
- **Discovery / trust:** `search_companies`, `describe_schema`, `verify_fact_lineage`, citation overrides
- **Screening:** `screen_universe`, `get_peer_comparables`, `get_pit_universe`, `get_compute_ready_stream`
- **Valuation (free Benchmark tier and up):** `compute_dcf`, `project_three_statement`, `compute_lbo`, `compute_accretion_dilution`, `forensic_audit`
- **Smart money (Institutional):** `get_insider_transactions`, `get_insider_sentiment`, `get_institutional_holdings`, `get_manager_portfolio`, `get_blockholders`, `get_top_holders`, `get_smart_money_flow`
- **State (CRUD):** watchlists, signals, reports, agents, inbox
- **Document generation (Pro):** `generate_dcf_xlsx` (Excel model + 5×5 sensitivity), `generate_comps_xlsx` (peer comps table), `generate_lbo_xlsx` (LBO model), `generate_research_brief_docx` (branded Word memo with citations); `render_report` (Markdown/DOCX download of a saved report) runs on every tier

### Connect once, use everywhere (`/account/settings/api`)

| Client | Config file |
|---|---|
| **Claude Desktop** *(recommended)* | `claude_desktop_config.json` |
| **Cursor** | `.cursor/mcp.json` |
| **Codex CLI** | `~/.codex/config.toml` |
| **Any HTTP client / Python SDK** | `https://mcp.valuein.biz/mcp` + `Authorization: Bearer <token>` |

Or skip the token: add `https://mcp.valuein.biz/workspace/mcp` as a custom connector and sign in with your valuein.biz login (OAuth); the token it gets works on that endpoint only, which serves the data tools plus your watchlists, signals and reports.

Your token is at `/account/settings/api` (regenerate any time). One token unlocks chat, MCP, the Python SDK, and the Bulk Data API at your tier.

---

## 7. First-week scorecard

You'll know the Workspace is delivering when, by end of week one, you have:

- [ ] A connected LLM key and your desktop AI wired to the MCP
- [ ] At least one **watchlist** that mirrors your real attention
- [ ] At least one **signal** firing into your Inbox
- [ ] One **research brief** run end-to-end and saved as a Report
- [ ] One report **published** at `/r/[slug]` (your first credibility deposit)

Five minutes a day on the Inbox, thirty minutes a week on a brief, and one published report a week. That's the whole habit — and it compounds into a research desk that runs itself and a public record of work that sells for you.

---

<div align="center">

**[Open the Workspace →](https://valuein.biz/workspace)**  ·  **[Read this guide online →](https://valuein.biz/try-workspace)**  ·  **[See pricing →](https://valuein.biz/pricing)**

<sub>Questions or friction? Email <a href="mailto:support@valuein.biz">support@valuein.biz</a> — we read every message.</sub>

</div>

---

_Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider._
