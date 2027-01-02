# How accuracy is measured

Every statement figure in the dataset carries the filing it came from. This page says how we measure whether the figures are right, what the published score means, and what you can check yourself.

Latest measurement, <!-- accuracy:measured_at:date -->2027-01-02<!-- /accuracy --> (S&P 500 universe, evaluable annual filings only), from [`baseline.json`](baseline.json):

| Bucket | Filings | Score |
|---|---:|---:|
| **Standardized facts — modern era (≥ 2010 XBRL)** — *the figure to quote* | <!-- accuracy:standardized_facts.by_era.modern_2010_onward.filings:count -->11,260<!-- /accuracy --> | **<!-- accuracy:standardized_facts.by_era.modern_2010_onward.accuracy_pct:pct -->96.79 %<!-- /accuracy -->** |
| Standardized facts — overall (all eras, evaluable filings) | <!-- accuracy:standardized_facts.overall.filings:count -->21,300<!-- /accuracy --> | **<!-- accuracy:standardized_facts.overall.accuracy_pct:pct -->97.85 %<!-- /accuracy -->** |
| Standardized facts — legacy era (< 2010), evaluable filings only — *do not cite* ⚠️ | <!-- accuracy:standardized_facts.by_era.legacy_pre_2010.filings:count -->10,040<!-- /accuracy --> | see `baseline.json` |
| **Facts without a standard name** (`standard_concept = 'Other'`; share that is rightly unmapped) | <!-- accuracy:unstandardized_facts.facts_with_standard_concept_other:millions -->39.7 M<!-- /accuracy --> | **<!-- accuracy:unstandardized_facts.accuracy_pct:pct -->58.55 %<!-- /accuracy -->** |

⚠️ Pre-2010 XBRL was optional, so many legacy filings carry no facts; filings with no testable facts are left out of the counts above (`filings` vs `filings_in_universe` in `baseline.json`), and the ones that remain carry fewer lines to test. **Quote the modern-era figure.** The numbers above are a dated measurement; [`baseline.json`](baseline.json) is the source.

---

## 1. What the score means

### 1.1 Standardized facts

A company's statements have to add up: assets equal liabilities plus equity, gross profit equals revenue less cost, the three cash flows explain the change in cash. So a wrong figure usually breaks an equation. We test each annual filing against a fixed set of such checks.

* A filing is **clean** when it passes every check in the set. One failed check makes the whole filing fail.
* Only **evaluable** filings count: those with at least one standardized figure to test. A filing with nothing to test is left out, never counted as a pass.
* Score = clean filings ÷ evaluable filings.

What does not count as a failure: the rounding of printed figures, and a gap that another line printed in the same filing explains. On some checks a small gap that nothing explains is a warning, not a failure. Some checks do not apply to every industry.

The set the score was graded against is fingerprinted in `baseline.json` (`identity_set`), so a figure that moves because the checks moved can be told from one that moves because the data did. `top_remaining_pareto` ranks the checks that fail most.

### 1.2 Facts without a standard name

Companies use thousands of tags, many of them their own. A fact whose tag has no standard name keeps its raw tag and value, with `standard_concept = 'Other'`. For a company's own tag or a rare disclosure that is right. The rest are **mapping gaps**: tags that should have a standard name and do not have one yet. Which of the two a tag is, is our own classification; both are counted in [`baseline.json`](baseline.json) (`unstandardized_facts`). Closing the gaps is ongoing work, not a solved problem.

### 1.3 How sure we are of a standard name

The score is about the numbers. How far a standard name itself has been checked is `review_confidence` on the `standard_concept` table:

* **`1.0` — checked.** The concept passed our automated checks. It does not mean an accountant reviewed it.
* **`0.7` — provisional.**

---

## 2. The equations you can test

[`identities.json`](identities.json) lists the standard accounting equations with a plain formula and the accounting rule each comes from. For example:

| Statement | Equation | Source |
|---|---|---|
| Balance sheet | `TotalAssets = TotalLiabilities + TemporaryEquity + TotalEquity` | FASB ASC 210 |
| Equity | `TotalEquity = ParentEquity + NoncontrollingInterest` | FASB ASC 810 |
| Income statement | `GrossProfit = TotalRevenue - CostOfRevenue` | FASB ASC 220 |
| Income statement | `ComprehensiveIncome = NetIncome + OtherComprehensiveIncome` | FASB ASC 220 |
| Per share | `EPSBasic = NetIncomeToCommon / WeightedAvgSharesBasic` | FASB ASC 260 |
| Cash flow | `NetChangeInCash = operating + investing + financing + exchange rates + lines printed outside the three sections` | FASB ASC 230; IAS 7.45 |

[`accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql) tests all of them on any plan's data, the free sample included, and lists the largest misses with a link to the SEC filing.

**A miss is not always an error.** Companies print lines that a textbook equation has no term for. Open the filing and look.

---

## 3. What the script does and does not reproduce

| | The published score | The public script |
|---|---|---|
| What it counts | Filings that pass every check | Tests that hold, equation by equation |
| Checks | All of the set named in `baseline.json` | The equations of `identities.json`, a part of that set |
| Not in the script | The sign of noncontrolling interests, share-count scale, parts within their totals, fiscal-period labels, a revenue check, and the rules that read a filing's other printed lines before a gap counts as a failure | |
| History | 1993 to today | What your plan reads: about five years on the sample |
| Allowed gap | Rounding of the printed figures; on some checks a small unexplained gap is a warning | Half a percent, a setting you can change |

So **the script does not reproduce the published score**, and its result differs from `baseline.json` in both directions. The score is our own measurement. The script, the equations and the filings are what you can check without taking our word for it.

---

## 4. Run it

### 4.1 Free sample

No token and no signup. (The free Benchmark token at [valuein.biz/signup/free](https://valuein.biz/signup/free) adds the full history, 1993 to today, of the same companies.)

```bash
# 1. Install DuckDB (one binary, no dependencies): https://duckdb.org/docs/installation
# 2. Run the script (no token). force_download fetches each table in one request (about 350 MB in all);
#    without it DuckDB asks for hundreds of small ranges and the no-token limit of 60 requests a
#    minute answers HTTP 429.
duckdb -c "INSTALL httpfs" -c "LOAD httpfs" -c "SET force_download = true" \
       -c ".read scripts/accuracy/accuracy_check.sql"
```

You get three tables: how many tests ran and held, the same per equation, and the 25 largest misses with their filings.

### 4.2 With a token

```bash
duckdb -c "INSTALL httpfs" -c "LOAD httpfs" \
  -c "CREATE SECRET (TYPE HTTP, EXTRA_HTTP_HEADERS MAP {'Authorization': 'Bearer ${VALUEIN_TOKEN}'})" \
  -c "SET VARIABLE valuein_bucket_base = 'https://data.valuein.biz/v1/pro'" \
  -c ".read scripts/accuracy/accuracy_check.sql"
# use .../v1/full for the Institutional tier
```

The script always reads S&P 500 members, current and former.

### 4.3 Offline

```bash
# Download the four tables the script reads (no token). Keep the names
# extensionless: the script appends only "/<table>" to the base path.
mkdir sample && for t in fact filing entity index_membership; do
  curl -sL -o sample/$t https://data.valuein.biz/v1/sample/$t; done

duckdb -c "SET VARIABLE valuein_bucket_base = 'file://$(pwd)/sample'" \
       -c ".read scripts/accuracy/accuracy_check.sql"
```

### 4.4 One figure at a time

Every `fact` row carries a `confidence_score` from 0 to 1, where 1.0 means no evidence against the figure:

```python
from valuein_sdk import ValueinClient

with ValueinClient() as client:  # reads VALUEIN_API_KEY from the environment
    df = client.run_query(
        "SELECT * FROM fact WHERE confidence_score >= 0.95 LIMIT 1000"
    )
```

Through the [MCP server](../MCP_TOOLS.md), `verify_fact_lineage` takes a figure back to the exact SEC filing, and `forensic_audit` runs accounting and restatement checks on one company:

```
verify_fact_lineage(ticker="AAPL", concept="TotalRevenue", period_end="2024-09-28")
forensic_audit(ticker="AAPL")
```

---

## 5. When it is measured

[`baseline.json`](baseline.json) is re-measured after each full production run and committed here with its date (`measured_at`). The measurement runs on our side; nothing in this repository recomputes it.

---

## 6. Limits

* **S&P 500 universe only.** The score covers current and former S&P 500 members, not the full 28,000+ companies. Expect a lower figure for very small companies, whose filings are tagged less carefully.
* **Internal consistency, not truth.** An equation cannot see an error that a company made on every line, or a wrong figure in a line no equation uses. `verify_fact_lineage` and the filing itself answer that.
* **Legacy era.** Pre-2010 filings carry fewer testable lines, so their score is not comparable with the modern one.
* **Mapping gaps exist.** See 1.2.

---

## 7. Sources of the equations

* FASB Accounting Standards Codification: ASC 210, 220, 230, 260, 360, 480, 505, 740, 810.
* SEC Regulation S-X, articles 5-02 and 5-03; IAS 1 and IAS 7.
* XBRL US-GAAP Taxonomy and Calculation Linkbase, 2009–2026.
* Penman, S. (2013). *Financial Statement Analysis and Security Valuation*, 5e. McGraw-Hill.

---

## License

This page and the accompanying SQL and JSON are Apache 2.0: use them, fork them, run them against your own data.

_Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider._
