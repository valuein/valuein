-- ============================================================================
-- accuracy_check.sql: test the standard accounting equations on Valuein data
-- ============================================================================
--
-- Anyone can run this on the free sample: no token, no card, no secrets.
--
--   duckdb -c "INSTALL httpfs" -c "LOAD httpfs" \
--          -c "SET force_download = true" \
--          -c ".read scripts/accuracy/accuracy_check.sql"
--
-- force_download fetches each table in one request (about 350 MB in all).
-- Without it DuckDB asks for hundreds of small ranges, and the no-token limit
-- of 60 requests a minute answers HTTP 429.
--
-- WHAT IT DOES
--   Takes the latest annual filing of each current and former S&P 500 company
--   for each year, reads that filing's own fiscal year, and tests the equations
--   of docs/accuracy/identities.json: does the balance sheet balance, does
--   gross profit equal revenue less cost, does the cash flow add up, and so on.
--
-- WHAT IT DOES NOT DO
--   It does not reproduce the published score. docs/accuracy/baseline.json is
--   measured by a longer set of checks, over the full history, and those checks
--   also read lines of the filing that this script leaves out. So the two
--   results differ, in both directions. This script lets you test the
--   data with equations you can look up in any accounting textbook, and open
--   the filing behind every miss.
--
-- A MISS IS NOT ALWAYS AN ERROR
--   Companies print lines that a textbook equation has no term for. RESULT 3
--   lists the largest misses with a link to the SEC filing: read the page.
--
-- OPTIONS: set them before .read-ing this file
--   SET VARIABLE valuein_bucket_base = 'file:///path/to/folder';
--       Local copies of fact, filing, entity and index_membership, each saved
--       under exactly that name with no extension. Or another plan's address,
--       such as https://data.valuein.biz/v1/pro with your Bearer token.
--   SET VARIABLE valuein_tolerance = 0.001;
--       The largest gap that still passes, as a share of the largest figure in
--       the equation. The default is 0.005 (half a percent), which absorbs the
--       rounding of printed figures. Use 0 for an exact match.
-- ============================================================================

SET memory_limit = '4GB';
SET threads = 4;

SET VARIABLE valuein_bucket_base =
    coalesce(getvariable('valuein_bucket_base'), 'https://data.valuein.biz/v1/sample');
SET VARIABLE valuein_tolerance =
    coalesce(getvariable('valuein_tolerance'), 0.005);

-- ----------------------------------------------------------------------------
-- 1. The filings: the latest annual filing per company and year
-- ----------------------------------------------------------------------------

CREATE OR REPLACE TEMP TABLE filings AS
SELECT f.accession_id, f.entity_id, f.report_date, f.form_type, f.filing_url, e.name
FROM read_parquet(getvariable('valuein_bucket_base') || '/filing') f
JOIN (SELECT DISTINCT cik
      FROM read_parquet(getvariable('valuein_bucket_base') || '/index_membership')
      WHERE index_name = 'SP500') m ON m.cik = f.entity_id
LEFT JOIN read_parquet(getvariable('valuein_bucket_base') || '/entity') e ON e.cik = f.entity_id
WHERE f.form_type IN ('10-K', '10-K/A', '20-F', '20-F/A', '40-F', '40-F/A')
QUALIFY row_number() OVER (PARTITION BY f.entity_id, year(f.report_date)
                           ORDER BY f.accepted_at DESC, f.accession_id DESC) = 1;

-- ----------------------------------------------------------------------------
-- 2. The figures: one row per filing, one column per line of its fiscal year
-- ----------------------------------------------------------------------------
-- `priority = 1` is the one row the dataset reads for a line. Flows are the full
-- year; balances are the last day of it.

CREATE OR REPLACE TEMP TABLE figures AS
WITH lines AS (
    SELECT f.accession_id, f.standard_concept AS line, max(f.numeric_value) AS amount
    FROM read_parquet(getvariable('valuein_bucket_base') || '/fact') f
    JOIN filings USING (accession_id, entity_id)
    WHERE f.priority = 1
      AND f.period_end = filings.report_date
      AND (f.period_start IS NULL OR f.period_span_days BETWEEN 350 AND 380)
      AND f.numeric_value IS NOT NULL
      AND f.standard_concept IN (
          'TotalAssets', 'CurrentAssets', 'TotalNoncurrentAssets', 'TotalLiabilities',
          'TotalCurrentLiabilities', 'TotalNoncurrentLiabilities', 'TotalLiabilitiesAndEquity',
          'TotalEquity', 'ParentEquity', 'NoncontrollingInterest', 'CommonEquity', 'PreferredEquity',
          'TemporaryEquity', 'TemporaryParentEquity', 'TemporaryNoncontrollingInterest',
          'PPENet', 'PPEGross', 'AccumulatedDepreciation', 'CashAndEquivalents', 'Inventory', 'TotalDebt',
          'TotalRevenue', 'CostOfRevenue', 'GrossProfit', 'PretaxIncome', 'IncomeTaxExpense',
          'IncomeContinuingOps', 'IncomeContinuingOpsIncludingNCI', 'NetIncome', 'NetIncomeIncludingNCI',
          'OtherComprehensiveIncome', 'OtherComprehensiveIncomeIncludingNCI', 'ComprehensiveIncome',
          'ComprehensiveIncomeIncludingNCI', 'NetIncomeToCommon', 'EPSBasic', 'WeightedAvgSharesBasic',
          'WeightedAvgSharesDiluted', 'NetChangeInCash', 'OperatingCashFlow', 'InvestingCashFlow',
          'FinancingCashFlow', 'FXEffectOnCash', 'NetCashFlowDiscontinued', 'NetCashFlowOther')
    GROUP BY ALL
)
SELECT accession_id, map_from_entries(list((line, amount))) AS v
FROM lines GROUP BY accession_id;

-- ----------------------------------------------------------------------------
-- 3. The equations: `total` should equal `parts`, or be at least `parts`
-- ----------------------------------------------------------------------------
-- An equation is tested only where the filing states every line it needs. A line
-- many companies do not have (such as noncontrolling interest) counts as zero
-- when it is absent: those are the ones inside coalesce().

CREATE OR REPLACE TEMP TABLE checks AS
SELECT accession_id, key, kind, total, parts, scale
FROM figures, LATERAL (VALUES
    -- Balance sheet
    ('bs_01_accounting_equation', '=', v['TotalAssets'],
        v['TotalLiabilities'] + coalesce(v['TemporaryEquity'], 0) + v['TotalEquity'], v['TotalAssets']),
    ('bs_02_assets_partition', '=', v['TotalAssets'],
        v['CurrentAssets'] + v['TotalNoncurrentAssets'], v['TotalAssets']),
    ('bs_03_liabilities_partition', '=', v['TotalLiabilities'],
        v['TotalCurrentLiabilities'] + v['TotalNoncurrentLiabilities'], v['TotalLiabilities']),
    ('bs_04_liab_and_equity_eq_assets', '=', v['TotalAssets'],
        v['TotalLiabilitiesAndEquity'], v['TotalAssets']),
    ('bs_07_ppe_net', '=', v['PPENet'],
        v['PPEGross'] - abs(v['AccumulatedDepreciation']), v['PPEGross']),  -- some companies file it as a negative
    -- Equity
    ('eq_01_total_parent_nci', '=', v['TotalEquity'],
        v['ParentEquity'] + coalesce(v['NoncontrollingInterest'], 0),
        greatest(abs(v['TotalEquity']), abs(v['ParentEquity']))),
    ('eq_02_parent_common_preferred', '=', v['ParentEquity'],
        v['CommonEquity'] + coalesce(v['PreferredEquity'], 0),
        greatest(abs(v['ParentEquity']), abs(v['CommonEquity']))),
    ('eq_03_temporary_split', '=', v['TemporaryEquity'],
        v['TemporaryParentEquity'] + coalesce(v['TemporaryNoncontrollingInterest'], 0), v['TemporaryEquity']),
    ('eq_04_liab_temp_equity', '=', v['TotalLiabilitiesAndEquity'],
        v['TotalLiabilities'] + coalesce(v['TemporaryEquity'], 0) + v['TotalEquity'],
        v['TotalLiabilitiesAndEquity']),
    -- Income statement
    ('is_01_gross_profit', '=', v['GrossProfit'],
        v['TotalRevenue'] - v['CostOfRevenue'], v['TotalRevenue']),
    ('is_04_continuing_ops', '=', coalesce(v['IncomeContinuingOpsIncludingNCI'], v['IncomeContinuingOps']),
        v['PretaxIncome'] - v['IncomeTaxExpense'], greatest(abs(v['PretaxIncome']), abs(v['IncomeTaxExpense']))),
    ('is_10_comprehensive_income', '=', v['ComprehensiveIncome'],
        v['NetIncome'] + v['OtherComprehensiveIncome'],
        greatest(abs(v['NetIncome']), abs(v['OtherComprehensiveIncome']))),
    ('is_11_comprehensive_income_consolidated', '=', v['ComprehensiveIncomeIncludingNCI'],
        v['NetIncomeIncludingNCI'] + v['OtherComprehensiveIncomeIncludingNCI'],
        greatest(abs(v['NetIncomeIncludingNCI']), abs(v['OtherComprehensiveIncomeIncludingNCI']))),
    -- Per share: earnings per share is printed to the cent, so the test allows a cent a share
    ('eps_01_basic_eps_consistency', '= within a cent', v['EPSBasic'],
        v['NetIncomeToCommon'] / nullif(v['WeightedAvgSharesBasic'], 0), v['EPSBasic']),
    ('eps_03_diluted_shares_ge_basic', '>=', v['WeightedAvgSharesDiluted'],
        v['WeightedAvgSharesBasic'], v['WeightedAvgSharesBasic']),
    -- Cash flow
    ('cf_01_big_five', '=', v['NetChangeInCash'],
        v['OperatingCashFlow'] + v['InvestingCashFlow'] + v['FinancingCashFlow']
          + coalesce(v['FXEffectOnCash'], 0) + coalesce(v['NetCashFlowDiscontinued'], 0)
          + coalesce(v['NetCashFlowOther'], 0),
        greatest(abs(v['OperatingCashFlow']), abs(v['InvestingCashFlow']), abs(v['FinancingCashFlow']))),
    -- Signs
    ('sp_01_total_assets_positive', '>', v['TotalAssets'], 0, 0),
    ('sp_03_cash_nonnegative', '>=', v['CashAndEquivalents'], 0, 0),
    ('sp_06_total_debt_nonnegative', '>=', v['TotalDebt'], 0, 0),
    ('sp_07_inventory_nonnegative', '>=', v['Inventory'], 0, 0),
    ('sp_08_gross_profit_le_revenue', '>=', v['TotalRevenue'], v['GrossProfit'], v['TotalRevenue']),
    ('sp_09_cogs_nonnegative', '>=', v['CostOfRevenue'], 0, 0)
) AS t(key, kind, total, parts, scale)
WHERE total IS NOT NULL AND parts IS NOT NULL;

CREATE OR REPLACE TEMP TABLE results AS
SELECT *,
       total - parts AS gap,
       CASE kind
           WHEN '='  THEN abs(total - parts) <= getvariable('valuein_tolerance') * abs(scale)
           WHEN '>=' THEN parts - total <= getvariable('valuein_tolerance') * abs(scale)
           WHEN '>'  THEN total > parts
           ELSE abs(total - parts) <= 0.01 + getvariable('valuein_tolerance') * abs(scale)
       END AS passed
FROM checks;

-- ----------------------------------------------------------------------------
-- RESULT 1: how many tests ran, and how many held
-- ----------------------------------------------------------------------------

SELECT count(DISTINCT accession_id)                      AS filings_tested,
       count(*)                                          AS tests,
       count(*) FILTER (WHERE passed)                    AS passed,
       round(100.0 * avg(passed::INT), 2)                AS pct_passed,
       getvariable('valuein_tolerance')                  AS tolerance
FROM results;

-- ----------------------------------------------------------------------------
-- RESULT 2: the same, per equation
-- ----------------------------------------------------------------------------

SELECT key,
       count(*)                                          AS tested,
       count(*) FILTER (WHERE NOT passed)                AS missed,
       round(100.0 * avg(passed::INT), 2)                AS pct_passed
FROM results GROUP BY key ORDER BY missed DESC, key;

-- ----------------------------------------------------------------------------
-- RESULT 3: the largest misses, each with its SEC filing. Read the page.
-- ----------------------------------------------------------------------------

SELECT r.key, f.name, f.form_type, f.report_date, r.total, r.parts, r.gap, f.filing_url
FROM results r JOIN filings f USING (accession_id)
WHERE NOT r.passed
ORDER BY abs(r.gap) / nullif(greatest(abs(r.total), abs(r.parts)), 0) DESC NULLS LAST, r.key, f.accession_id
LIMIT 25;
