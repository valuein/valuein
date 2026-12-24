# Valuein Query Cookbook

A collection of copy-pasteable **DuckDB** recipes for the Valuein SEC EDGAR
fundamentals dataset. Every query in this document runs against the tables
exposed by the SDK (`references`, `entity`, `security`, `filing`, `fact`, `ratio`,
`taxonomy_guide`, `index_membership`, `standard_concept`, `restatement_events`,
`filing_registrant`; the smart-money and Form ADV tables on Institutional; `client.tables()` lists what your
plan reads).

**Running a recipe.** Every recipe is plain SQL for `client.run_query(sql)`. Recipes that
contain `:cik`, `:trade_date` or `:trade_timestamp` are parameterised templates: replace the placeholder with a
literal (a CIK is a 10-digit string, `client.resolve("AAPL")` gives it). Recipes marked
*excerpt* continue an earlier recipe's CTEs and are not standalone.

```python
from valuein_sdk import ValueinClient

client = ValueinClient()  # reads VALUEIN_API_KEY; no key = free sample
cik = client.resolve("AAPL")["cik"].iloc[0]  # ticker -> 10-digit CIK

sql = """
    SELECT fa.standard_concept, fa.fiscal_year, f.filing_date, fa.numeric_value
    FROM   fact fa
    JOIN   filing f ON fa.accession_id = f.accession_id
    WHERE  f.entity_id = :cik
      AND  f.form_type = '10-K'
      AND  f.filing_date <= DATE '2024-01-31'
      AND  fa.standard_concept IN ('TotalRevenue', 'NetIncome')
      AND  fa.fiscal_period = 'FY'
      AND  fa.priority = 1  -- the filing's own row for the line
    ORDER  BY f.filing_date DESC, fa.fiscal_year DESC, fa.standard_concept
    LIMIT  10
""".replace(":cik", f"'{cik}'")  # bind the placeholder
print(client.run_query(sql))
```

**One row per line.** A filing can tag the same line twice: all revenue, and revenue from
contracts with customers only. Both rows carry the same `standard_concept`; `priority = 1`
marks the one chosen for the line. Every recipe on `fact` filters it. A 10-K also repeats
earlier years, so a pivot groups by `period_end`, never by the filing alone.

> All examples here work on the **Sample tier** (no token required) unless
> noted otherwise. Upgrade to **Benchmark** or **Pro** for full history and the
> full universe.

Related:

- [`data_catalog.md`](data_catalog.md) — canonical `standard_concept` names
- [`schema.json`](schema.json) — machine-readable column types
- [`examples/python/`](../examples/python/) — runnable end-to-end scripts

---

## Table of Contents

**Foundations**
- [1. Always start from `references`](#1-always-start-from-references)
- [2. Latest filing per company (`LATERAL`)](#2-latest-filing-per-company-lateral)
- [3. Pivot multiple concepts in one `fact` scan](#3-pivot-multiple-concepts-in-one-fact-scan)
- [4. The NULLIF + ABS safety pattern for ratios](#4-the-nullif--abs-safety-pattern-for-ratios)
- [5. Cash flow: `COALESCE` for YTD → quarterly](#5-cash-flow-coalesce-for-ytd--quarterly)
- [6. `QUALIFY` for latest-row filtering](#6-qualify-for-latest-row-filtering)

**Point-in-time discipline**
- [7. PIT-correct query (filing_date filter)](#7-pit-correct-query-filing_date-filter)
- [8. Millisecond PIT with `accepted_at`](#8-millisecond-pit-with-accepted_at)
- [9. Anti-pattern: filtering by `report_date`](#9-anti-pattern-filtering-by-report_date)

**Universe construction**
- [10. Survivorship-bias-free universe](#10-survivorship-bias-free-universe)
- [11. Current S&P 500 members](#11-current-sp-500-members)
  - [11b. One position per sub-industry, as of a date](#11b-one-position-per-sub-industry-as-of-a-date)
- [12. Historical S&P 500 (entries and exits)](#12-historical-sp-500-entries-and-exits)

**End-to-end recipes**
- [13. Factor screen (Quality + Growth + Efficiency)](#13-factor-screen-quality--growth--efficiency)
- [14. Two-stage DCF inputs](#14-two-stage-dcf-inputs)
- [15. Earnings momentum (YoY acceleration)](#15-earnings-momentum-yoy-acceleration)
- [16. 5-year revenue history for one ticker](#16-5-year-revenue-history-for-one-ticker)
- [17. Balance sheet snapshot](#17-balance-sheet-snapshot)
- [18. Gross margin trend](#18-gross-margin-trend)

**Reference**
- [19. Concept normalization: many XBRL tags → one name](#19-concept-normalization-many-xbrl-tags--one-name)
- [20. Common anti-patterns to avoid](#20-common-anti-patterns-to-avoid)

---

## Foundations

### 1. Always start from `references`

**Use when:** any cross-company query. `references` is the denormalized flat
join of `entity` + `security` with one row per security (carries `cik`,
`symbol`, `name`, `sector`, `is_active`, FIGI). Replaces the 2-table join you
would otherwise write. For index membership, `JOIN index_membership ON cik = cik`
(same column name on both sides since migration 0015) — there is no `is_sp500`
flag on `references` (dropped 2026-05-02 because it was snapshot-only and
single-index, both footguns the membership table avoids by design).

```sql
SELECT symbol, name, sector, is_active
FROM   "references"
WHERE  sector    ILIKE '%technology%'
  AND  is_active = TRUE
ORDER  BY name
LIMIT  20
```

> Why: every cross-company query that filters on sector or active status is
> a single scan starting here.

---

### 2. Latest filing per company (`LATERAL`)

**Use when:** you need "the most recent 10-K (or 10-Q) per company."

```sql
SELECT r.symbol, r.name, f.filing_date, f.accession_id
FROM   "references" r
JOIN   index_membership im ON im.cik = r.cik
JOIN   LATERAL (
    SELECT accession_id, filing_date
    FROM   filing
    WHERE  entity_id = r.cik
      AND  form_type = '10-K'
    ORDER  BY filing_date DESC
    LIMIT  1
) f ON TRUE
WHERE im.index_name   = 'SP500'
  AND im.removal_date IS NULL          -- current member
  AND r.is_active     = TRUE
  AND r.is_primary_ticker = TRUE    -- one row per company, not per security
```

> Why: `LATERAL` reads one row per outer row. Compared to a window function
> over all filings and then a `WHERE rn = 1`, this is much cheaper because
> DuckDB pushes the `LIMIT 1` down per company.

---

### 3. Pivot multiple concepts in one `fact` scan

**Use when:** you need several standardized concepts (revenue, net income,
equity, etc.) for the same filing. One scan, not N joins.

```sql
SELECT
    fa.accession_id,
    fa.period_end,
    MAX(CASE WHEN fa.standard_concept = 'TotalRevenue' THEN fa.numeric_value END) AS revenue,
    MAX(CASE WHEN fa.standard_concept = 'NetIncome'    THEN fa.numeric_value END) AS net_income,
    MAX(CASE WHEN fa.standard_concept = 'ParentEquity' THEN fa.numeric_value END) AS equity,
    MAX(CASE WHEN fa.standard_concept = 'TotalAssets'  THEN fa.numeric_value END) AS total_assets
FROM fact fa
WHERE fa.standard_concept IN
      ('TotalRevenue','NetIncome','ParentEquity','TotalAssets')
  AND fa.fiscal_period = 'FY'
  AND fa.priority = 1                  -- the filing's own row for the line
GROUP BY fa.accession_id, fa.period_end
```

> Why: a self-join per concept scales as O(N×concepts). `MAX(CASE WHEN ...)`
> reads `fact` once and pivots in a single aggregation. Keep `period_end` in the
> `GROUP BY`: a 10-K holds two or three years, and `MAX` over the whole filing would
> return the best year, not the latest.

---

### 4. The NULLIF + ABS safety pattern for ratios

**Use when:** any ratio. Zero denominators raise, and CAPEX sign varies by
filer — wrap every divisor in `NULLIF(x, 0)` and CAPEX in `ABS()`.
*Excerpt:* `p` is a pivoted `fact` CTE such as the one in recipe 3.

```sql
SELECT
    symbol,
    name,
    round(100.0 * net_income / NULLIF(revenue, 0),       1) AS net_margin_pct,
    round(ocf - ABS(capex),                              2) AS free_cash_flow
FROM   p  -- the pivoted fact CTE from recipe 3
```

> Why: dividing by zero crashes the query; `NULLIF` makes it `NULL` so the
> row survives. `ABS(capex)` normalizes the sign across filers (some report
> CAPEX as a negative cash outflow, others as a positive magnitude).

---

### 5. Cash flow: `COALESCE` for YTD → quarterly

**Use when:** you want *quarterly* cash-flow numbers. Q2 and Q3 10-Qs report
year-to-date cash flows, not the quarter in isolation.

```sql
SELECT
    entity_id,
    period_end,
    fiscal_period,                     -- on an FY row the value is the fourth quarter
    COALESCE(derived_quarterly_value, numeric_value) AS q_ocf
FROM   fact
WHERE  standard_concept = 'OperatingCashFlow'
  AND  (derived_quarterly_value IS NOT NULL OR period_span_days BETWEEN 80 AND 100)
QUALIFY row_number() OVER (
    PARTITION BY entity_id, period_end ORDER BY accepted_at DESC, priority DESC, concept
) = 1
```

> Why: `derived_quarterly_value` holds the isolated quarter: the year to date less the
> quarters before it. Fall back to `numeric_value` (the raw value from the filing) only
> where the row itself spans one quarter; on any other row it is six, nine or twelve
> months. Filter first and rank after, so the newest filing that states the quarter wins.

---

### 6. `QUALIFY` for latest-row filtering

**Use when:** "give me the latest row per group." Cleaner than a correlated
subquery, faster than `SELECT ... WHERE (pk, dt) IN (SELECT ...)`.

```sql
SELECT *
FROM   fact
WHERE  standard_concept = 'TotalRevenue'
  AND  fiscal_period    = 'FY'
  AND  priority         = 1
QUALIFY row_number() OVER (
    PARTITION BY entity_id, fiscal_year ORDER BY period_end DESC, accepted_at DESC
) = 1
```

> Why: `QUALIFY` is DuckDB's post-window filter. It runs after the window
> function and before `SELECT`, so there is no subquery nesting. `accepted_at DESC`
> settles the tie between the filings that repeat a year: the latest one wins.

---

## Point-in-time discipline

### 7. PIT-correct query (filing_date filter)

**Use when:** any backtest. You must filter facts by *when they became
public*, not by *when the fiscal period ended*.

```sql
SELECT
    fa.standard_concept,
    fa.fiscal_year,
    fa.period_end,
    f.filing_date,
    fa.numeric_value
FROM   fact    fa
JOIN   filing  f ON fa.accession_id = f.accession_id
WHERE  f.entity_id       = :cik
  AND  f.form_type       = '10-K'
  AND  f.filing_date    <= :trade_date         -- ← the PIT filter
  AND  fa.standard_concept IN ('TotalRevenue', 'NetIncome')
  AND  fa.fiscal_period  = 'FY'
  AND  fa.priority       = 1
ORDER  BY f.filing_date DESC, fa.period_end DESC, fa.standard_concept
```

> Why: `filing_date` is when the SEC received the filing — i.e. when the
> market could have known. Filtering by anything else leaks future data.

---

### 8. Millisecond PIT with `accepted_at`

**Use when:** intraday research where the intra-day filing timestamp matters.
The `fact` table carries `accepted_at` as a `TIMESTAMPTZ`.

```sql
SELECT fa.standard_concept, fa.period_start, fa.period_end, fa.numeric_value, fa.accepted_at
FROM   fact fa
WHERE  fa.entity_id        = :cik
  AND  fa.standard_concept = 'TotalRevenue'
  AND  fa.priority         = 1
  AND  fa.accepted_at     <= :trade_timestamp
ORDER  BY fa.accepted_at DESC, fa.period_end DESC, fa.period_span_days
LIMIT  1
```

> Why: `filing_date` is daily resolution. `accepted_at` is millisecond
> resolution — critical for same-day signals (earnings release → trade).

---

### 9. Anti-pattern: filtering by `report_date`

**DO NOT DO THIS.** `report_date` is the fiscal period end, not when the
market learned about it.

```sql
-- WRONG — leaks look-ahead bias
WHERE fa.period_end <= :trade_date
```

> Why this is wrong: Apple's Q4 2023 period ends 2023-09-30 but the 10-K is
> filed ~2023-11-03. Filtering by `period_end <= '2023-10-15'` returns
> facts that nobody could have seen on that date.

---

## Universe construction

### 10. Survivorship-bias-free universe

**Use when:** backtesting. Include delisted, bankrupt, and acquired companies.

```sql
SELECT cik, name, status, sector, fiscal_year_end
FROM   entity
WHERE  status != 'ACTIVE'           -- include everything non-active
```

> Why: most providers silently delete these rows. A backtest on
> "survivors only" makes every strategy look better than it is.

---

### 11. Current S&P 500 members

**Use when:** you want today's index constituents.

```sql
SELECT r.symbol, r.name, r.sector, r.exchange
FROM   "references" r
JOIN   index_membership im ON im.cik = r.cik
WHERE  im.index_name   = 'SP500'
  AND  im.removal_date IS NULL        -- current member
  AND  r.is_active     = TRUE
  AND  r.is_primary_ticker = TRUE    -- one row per company, not per security
ORDER  BY r.name
```

> Why: `index_membership` is the single source of truth for membership —
> current OR historical. JOIN on `cik = cik` (same column name on both
> sides post-migration 0015).

---

### 11b. One position per sub-industry, as of a date

**Use when:** building a diversified point-in-time portfolio. `references.sector`
is the *current* classification; `industry_classification` holds the SIC spell
in force on the date. `valid_to` is exclusive (NULL = current).

```sql
WITH pit AS (SELECT TIMESTAMPTZ '2015-06-30 00:00:00+00' AS t)
SELECT ic.sic_code, ic.industry, im.cik, r.symbol
FROM   pit
JOIN   index_membership im
       ON im.index_name = 'SP500'
      AND im.effective_date <= CAST(pit.t AS DATE)
      AND (im.removal_date IS NULL OR CAST(pit.t AS DATE) < im.removal_date)
JOIN   industry_classification ic
       ON ic.cik = im.cik
      AND ic.valid_from <= pit.t
      AND (ic.valid_to IS NULL OR pit.t < ic.valid_to)
JOIN   "references" r ON r.cik = im.cik
QUALIFY ROW_NUMBER() OVER (PARTITION BY ic.sic_code ORDER BY im.cik) = 1
ORDER  BY ic.sic_code
```

Run it with `ValueinClient().run_query(sql)`.

> Why: a company that changed SIC code is grouped by the code it held on the
> date, never by today's. There are no rows before a company's first
> evidence, so an earlier date returns no row for it (use the first spell if
> you want the nearest-in-time choice). SIC only; there is no GICS.

---

### 12. Historical S&P 500 (entries and exits)

**Use when:** "which companies *left* the S&P 500?" — membership timeline.
`index_membership` uses half-open `[)` semantics: `effective_date <= D < removal_date`.

```sql
SELECT
    e.name,
    e.status,
    r.symbol,
    im.effective_date AS joined_index,
    im.removal_date   AS left_index,
    im.removal_reason
FROM   index_membership im
JOIN   "references" r ON r.cik = im.cik
JOIN   entity      e ON e.cik = im.cik
WHERE  im.index_name  = 'SP500'
  AND  im.removal_date IS NOT NULL    -- they left the index
ORDER  BY im.removal_date DESC
```

> Why: `index_membership` records every entry and exit with `effective_date`
> / `removal_date`. The previous `references.is_sp500` flag was
> snapshot-only — dropped 2026-05-02.

---

## End-to-end recipes

### 13. Factor screen (Quality + Growth + Efficiency)

**Use when:** you want a multi-factor fundamental ranking. See
notebook [`03_survivorship_free_screening.ipynb`](../examples/notebooks/03_survivorship_free_screening.ipynb) (screen as of a date) and [`examples/python/pit_factor_dataset.py`](../examples/python/pit_factor_dataset.py) (export the factor file).

```sql
WITH latest AS (
    SELECT r.cik, r.symbol, r.name, r.sector,
           f.accession_id, f.filing_date
    FROM "references" r
    JOIN LATERAL (
        SELECT accession_id, filing_date
        FROM   filing
        WHERE  entity_id = r.cik AND form_type = '10-K'
        ORDER  BY filing_date DESC
        LIMIT  1
    ) f ON TRUE
    JOIN index_membership im ON im.cik = r.cik
    WHERE im.index_name   = 'SP500'
      AND im.removal_date IS NULL
      AND r.is_active     = TRUE
      AND r.is_primary_ticker = TRUE    -- one row per company, not per security
),
prior AS (
    SELECT l.cik, f.accession_id AS prior_accession_id
    FROM latest l
    JOIN LATERAL (
        SELECT accession_id
        FROM   filing
        WHERE  entity_id = l.cik
          AND  form_type = '10-K'
          AND  filing_date < l.filing_date
        ORDER  BY filing_date DESC
        LIMIT  1
    ) f ON TRUE
),
latest_facts AS (
    SELECT fa.accession_id,
        MAX(CASE WHEN fa.standard_concept = 'TotalRevenue' THEN fa.numeric_value END) AS revenue,
        MAX(CASE WHEN fa.standard_concept = 'NetIncome'    THEN fa.numeric_value END) AS net_income,
        MAX(CASE WHEN fa.standard_concept = 'ParentEquity' THEN fa.numeric_value END) AS equity,
        MAX(CASE WHEN fa.standard_concept = 'TotalAssets'  THEN fa.numeric_value END) AS total_assets
    FROM fact fa
    WHERE fa.standard_concept IN
          ('TotalRevenue','NetIncome','ParentEquity','TotalAssets')
      AND fa.fiscal_period = 'FY'
      AND fa.priority = 1
    GROUP BY fa.accession_id, fa.period_end
    QUALIFY row_number() OVER (        -- the filing's own year, not one it repeats
        PARTITION BY fa.accession_id ORDER BY fa.period_end DESC) = 1
),
prior_facts AS (
    SELECT fa.accession_id,
        MAX(CASE WHEN fa.standard_concept = 'TotalRevenue' THEN fa.numeric_value END) AS revenue,
        MAX(CASE WHEN fa.standard_concept = 'NetIncome'    THEN fa.numeric_value END) AS net_income
    FROM fact fa
    WHERE fa.standard_concept IN ('TotalRevenue','NetIncome')
      AND fa.fiscal_period = 'FY'
      AND fa.priority = 1
    GROUP BY fa.accession_id, fa.period_end
    QUALIFY row_number() OVER (
        PARTITION BY fa.accession_id ORDER BY fa.period_end DESC) = 1
)
SELECT
    l.symbol, l.name, l.sector,
    round(100.0 * lf.net_income / NULLIF(lf.equity, 0),       2) AS roe_pct,
    round(100.0 * (lf.revenue - pf.revenue)
                / NULLIF(pf.revenue, 0),                      1) AS rev_yoy_pct,
    round(       lf.revenue / NULLIF(lf.total_assets, 0),     3) AS asset_turnover
FROM latest l
JOIN latest_facts lf ON lf.accession_id = l.accession_id
LEFT JOIN prior p    ON p.cik           = l.cik
LEFT JOIN prior_facts pf ON pf.accession_id = p.prior_accession_id
```

Then z-score and composite-rank in pandas — see the script.

---

### 14. Two-stage DCF inputs

**Use when:** you want raw inputs for your own DCF. Full script:
[`examples/python/dcf_inputs.py`](../examples/python/dcf_inputs.py).

```sql
WITH fy_10k AS (
    SELECT
        fa.fiscal_year, fa.period_end,
        MAX(CASE WHEN fa.standard_concept = 'OperatingCashFlow' THEN fa.numeric_value END) AS ocf,
        MAX(CASE WHEN fa.standard_concept = 'CAPEX'             THEN fa.numeric_value END) AS capex
    FROM fact fa
    JOIN filing  f  ON fa.accession_id = f.accession_id
    JOIN "references" r ON f.entity_id   = r.cik
    WHERE r.symbol         = 'MSFT'
      AND f.form_type      = '10-K'
      AND fa.fiscal_period = 'FY'
      AND fa.standard_concept IN ('OperatingCashFlow', 'CAPEX')
      AND fa.priority      = 1
    GROUP BY fa.accession_id, fa.fiscal_year, fa.period_end
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY fa.fiscal_year ORDER BY fa.period_end DESC, MAX(fa.accepted_at) DESC) = 1
)
SELECT fiscal_year, period_end,
       ocf, ABS(capex) AS capex_abs,
       ocf - ABS(capex) AS fcf
FROM   fy_10k
WHERE  ocf IS NOT NULL AND capex IS NOT NULL
ORDER  BY fiscal_year DESC
LIMIT  5
```

There is no stored DCF to cross-check against: a valuation needs your assumptions. The SDK
runs the full model on these inputs (plus net debt and shares) from the latest annual filing
known at the client's `as_of`, and returns every input with its `fact_id` and accession:

```python
from valuein_sdk import ValueinClient

client = ValueinClient()  # reads VALUEIN_API_KEY; no key = free sample
result = client.dcf("MSFT", stage1_growth_rate=0.08, wacc=0.09, terminal_growth_rate=0.025)
print(result.value_per_share, result.enterprise_value)
print(result.inputs_frame()[["name", "value", "fact_id", "accession_id"]])
```

The MCP `compute_dcf` tool runs the same model from an AI assistant. Walk-through:
[`examples/notebooks/10_dcf_valuation.ipynb`](../examples/notebooks/10_dcf_valuation.ipynb).

---

### 15. Earnings momentum (YoY acceleration)

**Use when:** classic momentum factor — rank by YoY growth of revenue and
earnings. To build a point-in-time file of it, use
[`examples/python/pit_factor_dataset.py`](../examples/python/pit_factor_dataset.py) (add a growth ratio such as `revenue_cagr_1y`).

```sql
-- Excerpt: continues recipe 13, which defines the `latest` / `prior` CTEs (same skeleton);
-- `latest_pivot` / `prior_pivot` are its `latest_facts` / `prior_facts` CTEs.
SELECT
    l.symbol, l.name, l.sector,
    round(100.0 * (lp.revenue    - pp.revenue)    / NULLIF(pp.revenue, 0),    1) AS rev_yoy_pct,
    round(100.0 * (lp.net_income - pp.net_income) / NULLIF(ABS(pp.net_income), 0), 1) AS ni_yoy_pct
FROM latest l
JOIN latest_pivot lp ON lp.accession_id = l.accession_id
JOIN prior        p  ON p.cik           = l.cik
JOIN prior_pivot  pp ON pp.accession_id = p.prior_accession_id
WHERE lp.revenue IS NOT NULL AND pp.revenue IS NOT NULL
ORDER BY rev_yoy_pct DESC
LIMIT 20
```

> Why `ABS` on the denominator: a company that swung from net loss to net
> profit would otherwise produce a nonsensically negative growth rate.

---

### 16. 5-year revenue history for one ticker

**Use when:** you want a clean 5-year time series from annual 10-Ks.

```sql
SELECT
    fa.fiscal_year,
    fa.period_end,
    round(fa.numeric_value / 1e9, 2) AS revenue_bn_usd
FROM   fact    fa
JOIN   filing  f  ON fa.accession_id = f.accession_id
JOIN   "references" r ON f.entity_id  = r.cik
WHERE  r.symbol           = 'NVDA'
  AND  r.is_active        = TRUE
  AND  f.form_type        = '10-K'
  AND  fa.standard_concept = 'TotalRevenue'
  AND  fa.fiscal_period    = 'FY'
  AND  fa.priority         = 1
QUALIFY row_number() OVER (
    PARTITION BY fa.fiscal_year ORDER BY fa.period_end DESC, fa.accepted_at DESC
) = 1
ORDER  BY fa.fiscal_year DESC
LIMIT  5
```

> Why `QUALIFY` here: each 10-K contains comparative periods. Without the
> row-number filter you would see duplicates — current year + two comparative
> prior years in every filing.

---

### 17. Balance sheet snapshot

**Use when:** you want all balance sheet line items from the latest 10-K in
one shot.

```sql
WITH latest AS (
    SELECT f.accession_id
    FROM   filing    f
    JOIN   "references" r ON f.entity_id = r.cik
    WHERE  r.symbol    = 'AAPL'
      AND  f.form_type = '10-K'
    ORDER  BY f.filing_date DESC
    LIMIT  1
)
SELECT
    fa.standard_concept,
    fa.period_end,
    round(fa.numeric_value / 1e9, 3) AS value_bn
FROM fact fa
JOIN latest l ON fa.accession_id = l.accession_id
WHERE fa.standard_concept IN (
    'CashAndEquivalents',
    'CurrentAssets',
    'TotalAssets',
    'TotalLiabilities',
    'ParentEquity'
)
  AND fa.priority = 1
QUALIFY row_number() OVER (
    PARTITION BY fa.standard_concept ORDER BY fa.period_end DESC
) = 1
ORDER BY fa.standard_concept
```

---

### 18. Gross margin trend

**Use when:** margin analysis. Pivot revenue and gross profit on the same
filing, then compute the ratio.

```sql
SELECT
    fa.fiscal_year,
    round(100.0 * gp / NULLIF(rev, 0), 1) AS gross_margin_pct,
    round(rev / 1e9, 2) AS revenue_bn,
    round(gp  / 1e9, 2) AS gross_profit_bn
FROM (
    SELECT
        fa.fiscal_year,
        MAX(CASE WHEN fa.standard_concept = 'TotalRevenue' THEN fa.numeric_value END) AS rev,
        MAX(CASE WHEN fa.standard_concept = 'GrossProfit'  THEN fa.numeric_value END) AS gp
    FROM fact    fa
    JOIN filing  f  ON fa.accession_id = f.accession_id
    JOIN "references" r ON f.entity_id   = r.cik
    WHERE r.symbol         = 'AAPL'
      AND f.form_type      = '10-K'
      AND fa.fiscal_period = 'FY'
      AND fa.standard_concept IN ('TotalRevenue', 'GrossProfit')
      AND fa.priority      = 1
    GROUP BY fa.fiscal_year, fa.period_end, fa.accession_id
    QUALIFY row_number() OVER (
        PARTITION BY fa.fiscal_year ORDER BY fa.period_end DESC, MAX(fa.accepted_at) DESC) = 1
) fa
ORDER BY fiscal_year DESC
LIMIT 5
```

---

## Reference

### 19. Concept normalization: many XBRL tags → one name

**Use when:** you want to see how standardization works. No private mapping
table needed — both the raw and canonical names are on the `fact` row.

```sql
SELECT DISTINCT
    fa.concept          AS raw_xbrl_tag,
    fa.standard_concept AS canonical_name
FROM   fact fa
WHERE  fa.standard_concept = 'TotalRevenue'
ORDER  BY fa.concept
LIMIT  20
```

> Why: `fact.concept` = raw SEC XBRL tag, `fact.standard_concept` =
> canonical label. Query canonical names for cross-company work; inspect
> raw names only for debugging.

---

### 20. Common anti-patterns to avoid

| Anti-pattern | Fix |
|---|---|
| Filtering by `fa.period_end <= trade_date` in backtests | Use `f.filing_date <= trade_date` |
| `WHERE status = 'ACTIVE'` (survivorship bias) | Drop the filter for universe construction |
| Dividing without `NULLIF(denominator, 0)` | Always wrap divisors |
| Using raw XBRL tags (`'Revenues'`, `'NetIncomeLoss'`) | Use canonical `standard_concept` names (`'TotalRevenue'`, `'NetIncome'`) |
| Joining `entity` + `security` + `index_membership` by hand | Start from `references` |
| Self-join per concept for multi-concept pivots | One `fact` scan with `MAX(CASE WHEN ...)` |
| Correlated subquery for latest-per-group | `QUALIFY row_number() OVER (...) = 1` |
| Reading `fact` by `standard_concept` alone (a filing can tag a line twice) | `priority = 1` |
| `MAX(CASE WHEN ...)` grouped by the filing alone (a 10-K repeats earlier years) | Group by `accession_id, period_end` |
| Raw `numeric_value` for quarterly cash flows | Recipe 5: `derived_quarterly_value`, else the value of a row that spans one quarter |
| Subtracting CAPEX as-is from OCF | Wrap CAPEX in `ABS()` — sign varies by filer |

---

## See also

- [`examples/python/getting_started.py`](../examples/python/getting_started.py) — first run
- [`examples/python/financial_analysis.py`](../examples/python/financial_analysis.py) — intermediate patterns
- [`examples/python/pit_backtest.py`](../examples/python/pit_backtest.py) — PIT discipline in depth
- [`examples/python/entity_screening.py`](../examples/python/entity_screening.py) — screen as of a past date
- [`examples/python/dcf_inputs.py`](../examples/python/dcf_inputs.py) — DCF assembly
- [`examples/python/pit_factor_dataset.py`](../examples/python/pit_factor_dataset.py) — point-in-time factor dataset

---

_Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider._
