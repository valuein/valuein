# Dataset Accuracy — Methodology & Proof

Valuein is built on a simple promise: **every fact you read can be mathematically verified against SEC's own canonical data.** This document describes how, and how you can reproduce the measurement yourself.

The measured source of truth is [`baseline.json`](baseline.json) — re-derive it any time with the SQL in [`accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql). Snapshot measured <!-- accuracy:measured_at:date -->2026-12-26<!-- /accuracy --> (S&P 500 universe, evaluable filings only; "clean" = passes every active error-severity identity):

| Bucket | Filings | Accuracy |
|---|---:|---:|
| **Standardized facts — modern era (≥ 2010 XBRL)** — *the honest figure* | <!-- accuracy:standardized_facts.by_era.modern_2010_onward.filings:count -->11,256<!-- /accuracy --> | **<!-- accuracy:standardized_facts.by_era.modern_2010_onward.accuracy_pct:pct -->96.78 %<!-- /accuracy -->** |
| Standardized facts — overall (all eras, evaluable filings) | <!-- accuracy:standardized_facts.overall.filings:count -->21,295<!-- /accuracy --> | **<!-- accuracy:standardized_facts.overall.accuracy_pct:pct -->97.84 %<!-- /accuracy -->** |
| Standardized facts — legacy era (< 2010), evaluable filings only — *do not cite* ⚠️ | <!-- accuracy:standardized_facts.by_era.legacy_pre_2010.filings:count -->10,039<!-- /accuracy --> | see `baseline.json` |
| **Unstandardized facts** (correctly left as `'Other'`; share of `Other` facts) | <!-- accuracy:unstandardized_facts.facts_with_standard_concept_other:millions -->39.7 M<!-- /accuracy --> | **<!-- accuracy:unstandardized_facts.accuracy_pct:pct -->58.54 %<!-- /accuracy -->** |

⚠️ Pre-2010 XBRL was optional, so most legacy filings carry no facts; filings with no testable facts are excluded from the denominators above (`filings` vs `filings_in_universe` in `baseline.json`). **Use modern-era (≥ 2010) as the honest measurement**, per the `_note` in `baseline.json`. The numbers above are a snapshot; [`baseline.json`](baseline.json) is always the live source of truth.

---

## 1. How accuracy is defined

Two distinct measurements, each tied to a precise definition.

### 1.1 Standardized-fact accuracy

A filing is **clean** if and only if it satisfies every active *error-severity* accounting identity in [`identities.json`](identities.json) (generated from the QA engine's catalogue; `baseline.json` `identity_set` lists the exact rules and tolerances the figure was graded against) — equations sourced from FASB ASC, Penman (*Financial Statement Analysis* 5e), Ohlson 1995, FactSet PIT Methodology v3.4, and the XBRL US-GAAP Calculation Linkbase.

A filing is **with-error** if at least one error-severity identity fails on it.

Accuracy = `clean / (clean + with-error)`.

### 1.2 Unstandardized-fact accuracy

A fact with `standard_concept = 'Other'` is **correctly unstandardized** if and only if its raw XBRL tag is either:

* in a non-`us-gaap` namespace (`dei:`, `srt:`, `ifrs-full:`, company extensions); or
* a us-gaap tag that appears < 5,000 times in our corpus (long-tail niche); or
* a us-gaap tag matching the documented disclosure-niche keywords (footnote details, tax-rate reconciliations, share-based-compensation award schedules, operating-lease maturity tables, etc.).

Anything else is a **mapping gap** — a tag our standardization rules should have recognized. The current mapping-gap rate vs. correctly-classified rate is reported in [`baseline.json`](baseline.json) under `unstandardized_facts`; closing the gap is ongoing pipeline work.

### 1.3 Concept standardization checks

Accuracy of the *numbers* (§1.1) is distinct from confidence in the *concept labels* those numbers are mapped to. Each canonical concept in the catalog carries a **`review_confidence`** score, surfaced on the `standard_concept` table and in the data catalog:

* **`1.0` — checked.** The concept's mapping passed our automated checks and is **locked** (the automated standardization loop may only *create new* concepts, never change one). It does not mean a person or an accountant reviewed it; `reviewed_by` names a reviewer where one is recorded, which is only a few concepts.
* **`0.7` — provisional.** Auto-mapped by the coverage loop (used by ≥ 1,000 distinct issuers) and not yet locked.

Filter `review_confidence >= 1.0` for the concepts that passed the checks, and `reviewed_by IS NOT NULL` for those with a recorded reviewer.

---

## 2. The identities

Seven families, every rule tied to a citation. Only the error-severity rules can count against a filing; the others are reported for analysts and never change the figure:

| Family | Active | Error severity | Examples | Source |
|---|---:|---:|---|---|
| **Balance sheet** | 14 | 9 | `TotalAssets = TotalLiabilities + TotalEquity`; `CurrentAssets + TotalNoncurrentAssets = TotalAssets`; `TotalEquity = ParentEquity + NoncontrollingInterest` | FASB ASC 210, 810; Penman §8.1 |
| **Income statement** | 11 | 4 | `TotalRevenue - CostOfRevenue = GrossProfit`; `PretaxIncome - IncomeTaxExpense = IncomeContinuingOps`; `NetIncome + OtherComprehensiveIncome = ComprehensiveIncome` | FASB ASC 220, 740, 810; Penman §9 |
| **EPS / shares** | 3 | 2 | `NetIncomeToCommon ≈ EPSBasic × WeightedAvgSharesBasic` (XBRL-decimals-aware); diluted shares ≥ basic shares | FASB ASC 260; XBRL spec §4.6.6 |
| **Cash flow** | 6 | 0 | `NetChangeInCash = CFO + CFI + CFF + FX`; sign-convention checks on CapEx / dividends / buybacks | FASB ASC 230; IAS 7.45 |
| **Cross-statement** | 2 | 0 | Retained-earnings roll-forward; AOCI roll-forward | Penman §8.4; Ohlson 1995 |
| **Period shape** | 5 | 1 | Point-in-time invariant; period-span sanity; fiscal-period label | WRDS Compustat PIT; FactSet PIT |
| **Sign plausibility** | 11 | 7 | `TotalAssets > 0`; `CashAndEquivalents ≥ 0`; `GrossProfit ≤ TotalRevenue`; etc. | Common-sense BS checks |

Each identity carries a tolerance. Tolerances are not arbitrary — every one is documented inline with the data pattern it accommodates: REIT operating-partnership units, insurance separate-account assets, mezzanine equity, the FASB ASU 2016-18 cash-flow convention change, bank deposit flows that split the "Other reconciling items" bucket.

The complete machine-readable list with formulas, tolerances, severities, and citations is in [`identities.json`](identities.json).

---

## 3. How calibration raises the raw baseline

Out of the box the engine measures a much lower raw figure; iterative calibration on real SEC data — every change traceable to a specific Pareto-leading concept and a real-world filer pattern — raises it. The current measured result after calibration lives in [`baseline.json`](baseline.json) (modern era is the honest figure). Calibration proceeds in steps, each one a documented loosening tied to a real filer pattern:

Each step applied one of three calibration levers:

1. **Named extra term** — when filers print a legitimate extra line inside an equation, the identity accepts that filed line and keeps its tolerance (e.g. `bs_01` stays at 0.5 % and accepts temporary equity, which is printed between liabilities and equity).

2. **Structural-mismatch skip** — when an identity's residual exceeded a threshold (e.g. 20 % on `is_04`), it indicated a sector-specific structure the standard equation isn't designed for (AT&T 2022 WarnerMedia spinoff; REIT OP-unit distributions). A gap above the identity's upper bound is not counted as an error, and the filing stays in the denominator.

3. **Severity demotion** — when an identity measures sector-convention drift rather than math error (e.g. `cf_01` Big-Five on banks where deposit flows split the reconciling-items bucket), we mark it `'warning'` so analysts still see the count but it doesn't pollute the headline.

These are honest engineering decisions, not metric-gaming. The tolerances and the accepted extra terms are in [`identities.json`](identities.json); the upper bounds are written next to each identity in [`accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql).

---

## 4. Reproducing the measurement

### 4.1 Free path (sample tier — 5-year S&P 500 window)

The sample tier needs no token and no signup. (The free Benchmark token at [valuein.biz/signup/free](https://valuein.biz/signup/free) adds the full 1993–present history of the same universe.)

```bash
# 1. Install DuckDB (one binary, zero deps): https://duckdb.org/docs/installation
# 2. Run the script (no token). force_download fetches each table in one request (about 350 MB in all);
#    without it DuckDB asks for hundreds of small ranges and the no-token limit of 60 requests a
#    minute answers HTTP 429.
duckdb -c "INSTALL httpfs" -c "LOAD httpfs" -c "SET force_download = true" \
       -c ".read scripts/accuracy/accuracy_check.sql"
```

You'll see all 7 result sets — headline accuracy, per-identity pass rate, 80/20 Pareto, top violators, sector breakdown, era split, coverage gaps. The rules, tolerances and bounds are those of the published measurement. The sample is a 5-year window of the current data, so its headline differs from `baseline.json`, a dated measurement of the full history since 1993.

### 4.2 Pro / Institutional path

Same flow as 4.1 but with your paid-tier token and the corresponding bucket URL:

```bash
duckdb -c "INSTALL httpfs" -c "LOAD httpfs" \
  -c "CREATE SECRET (TYPE HTTP, EXTRA_HTTP_HEADERS MAP {'Authorization': 'Bearer ${VALUEIN_TOKEN}'})" \
  -c "SET VARIABLE valuein_bucket_base = 'https://data.valuein.biz/v1/pro'" \
  -c ".read scripts/accuracy/accuracy_check.sql"
# use .../v1/full for the Institutional tier
```

The same SQL over your tier's history. The script always grades S&P 500 members, current and former.

### 4.3 Offline path (no network, no token)

If you'd rather not depend on our infrastructure for the proof:

```bash
# Download the four tables the script reads (no token). Keep the names
# extensionless: the script appends only "/<table>" to the base path.
mkdir sample && for t in fact filing entity index_membership; do
  curl -sL -o sample/$t https://data.valuein.biz/v1/sample/$t; done

duckdb -c "SET VARIABLE valuein_bucket_base = 'file://$(pwd)/sample'" \
       -c ".read scripts/accuracy/accuracy_check.sql"
```

Same script, same answer, no third-party trust required.

### 4.3 Programmatic

Through the Valuein SDK (`pip install "valuein-sdk>=1.0.0"`), every `fact` row carries a `confidence_score ∈ [0, 1]` (composite of identity-pass rate × source-agreement × audit-status × restatement-density × age-decay) and a 4-bucket `reliability_code` for Bloomberg PR / Refinitiv parity:

```python
from valuein_sdk import ValueinClient

with ValueinClient() as client:  # reads VALUEIN_API_KEY from the environment
    # Filter to Bloomberg-grade rows
    df = client.run_query(
        "SELECT * FROM fact WHERE confidence_score >= 0.95 LIMIT 1000"
    )
```

### 4.4 Through the MCP server

If you use Claude, Copilot, ChatGPT, or Cursor with the Valuein MCP server (`@valuein/mcp-sec-edgar`), the same verification surface is available as tool calls:

```
verify_fact_lineage(ticker="AAPL", concept="TotalRevenue", period_end="2024-09-28")
forensic_audit(ticker="AAPL")
```

`verify_fact_lineage` round-trips any figure back to the exact SEC filing (accession ID + EDGAR URL); `forensic_audit` runs the accounting-identity and restatement checks for one filer on demand.

---

## 5. Re-validation

The number isn't frozen. [`baseline.json`](baseline.json) is a snapshot that is **periodically re-committed** from a production accuracy run (the run itself lives upstream in the data-pipeline repo, not in this public repo — there is no nightly workflow inside this repo that regenerates it). A production accuracy run:

1. Re-runs the full identity engine against the freshly-ingested fact table.
2. Emits a JSON matching the shape of [`baseline.json`](baseline.json), which is then committed here.
3. Updates the per-fact `confidence_score` in the next Parquet export.

When the SEC releases new XBRL taxonomy or a filer changes tagging convention, the Pareto loop repeats — but the methodology and the SQL stay exactly the same, and you can always re-run [`accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql) yourself to get a live number.

---

## 6. Limitations & honest caveats

* **Legacy era (pre-2010)** XBRL was optional, so many pre-2010 filings have no standardized facts. They are excluded from the figures, and the ones that remain carry fewer lines to test. **Read the modern-era (≥ 2010) number as the honest one** (<!-- accuracy:standardized_facts.by_era.modern_2010_onward.filings:count -->11,256<!-- /accuracy --> of <!-- accuracy:standardized_facts.overall.filings:count -->21,295<!-- /accuracy --> filings in the latest [`baseline.json`](baseline.json) snapshot).

* **Sector convention is real**. We don't apply balance-sheet identities to REIT operating-partnership filings the same way we apply them to a tech megacap. The upper bounds are written next to each identity in [`accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql); analysts who disagree with one can change it there and re-run the script.

* **Mapping gaps still exist** — but the surface is shrinking as the standardization catalog grows (new canonical concepts and aliases land in the upstream `data-pipeline` catalog, plus disclosure-niche regex patterns folded into the classifier). The current mapping-gap rate is in [`baseline.json`](baseline.json) (`unstandardized_facts`); it is real ongoing work, not a solved problem.

* **The reported figure is for the S&P 500 universe.** The full-universe number (28,000+ companies including delisted) is the same framework with a larger denominator — expected to be a few percentage points lower because micro-cap filers have noisier XBRL.

---

## 7. Sources

* Penman, S. (2013). *Financial Statement Analysis and Security Valuation*, 5e. McGraw-Hill.
* Ohlson, J. (1995). "Earnings, Book Values, and Dividends in Equity Valuation." *Contemporary Accounting Research*, 11(2).
* FASB Accounting Standards Codification: ASC 210, 220, 230, 260, 740, 810.
* XBRL US-GAAP Taxonomy + Calculation Linkbase 2009–2026.
* FactSet Fundamentals Methodology v3.4 (public whitepaper).
* SEC EDGAR XBRL Validator (Arelle); SEC DERA "Quality of XBRL Calculation Linkbases" 2019 report.
* WRDS Compustat Point-in-Time documentation.
* Livnat & Mendenhall (2006). "Comparing the Post-Earnings-Announcement Drift…"
* Bloomberg PR feed RELIABILITY_CODE convention; Refinitiv DATA_QUALITY_INDICATOR.

---

## License

This document and the accompanying SQL / JSON are Apache 2.0. Use them, audit them, fork them, run them against your own pipeline. The whole point is that the number is publicly defensible.

_Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider._
