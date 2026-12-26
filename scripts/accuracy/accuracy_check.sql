-- ============================================================================
-- accuracy_check.sql — Valuein dataset accuracy proof, end-to-end DuckDB
-- ============================================================================
--
-- Self-contained, no-secrets script that anyone can run against the Valuein
-- Parquet exports to *independently verify* the accuracy claims in
-- docs/accuracy/methodology.md.
--
--   ┌─────────────────────────────────────────────────────────────────────────────┐
--   │  TWO WAYS TO RUN — same SQL, same answer.                                   │
--   │                                                                             │
--   │  A. Online, no token (S&P 500 sample, 5-year window)                        │
--   │     duckdb -c "INSTALL httpfs" -c "LOAD httpfs" \                           │
--   │            -c "SET force_download = true" \                                 │
--   │            -c ".read scripts/accuracy/accuracy_check.sql"                   │
--   │     force_download fetches each table in one request (about 350 MB in all). │
--   │     Without it DuckDB asks for hundreds of small ranges, and the no-token   │
--   │     limit of 60 requests a minute answers HTTP 429.                         │
--   │     (paid tiers: Bearer token via CREATE SECRET + a tier URL, see below)    │
--   │                                                                             │
--   │  B. Offline (no network, no token)                                          │
--   │     1. Save fact, filing, entity, index_membership as local files named     │
--   │        exactly <table> (no extension)                                       │
--   │     2. duckdb -c "SET VARIABLE valuein_bucket_base = 'file:///path/to/sample'" │
--   │            -c ".read scripts/accuracy/accuracy_check.sql"                   │
--   └─────────────────────────────────────────────────────────────────────────────┘
--
-- The script reads four tables — fact, filing, entity, index_membership —
-- served at <valuein_bucket_base>/<table>.  No file extension on the URL
-- path; the edge gateway returns Parquet bytes addressed by table name.
-- Local files are named exactly <table>, with no extension (see Option B above).
--
-- For Pro / Institutional tiers, override the bucket path to your tier's
-- URL prefix (https://data.valuein.biz/v1/pro or .../v1/full).  Same script.
--
-- ----------------------------------------------------------------------------
-- What this script does (every error-severity identity, 7 result sets)
-- ----------------------------------------------------------------------------
--
--   1.  Build the universe — the latest annual filing per (S&P 500 company,
--       year of the report date): 10-K / 20-F / 40-F and their amendments.
--   2.  Test every error-severity identity of docs/accuracy/identities.json on
--       every period a filing reports.  These are the rules baseline.json was
--       graded against (its `identity_set`).  Identities with severity
--       'warning' or 'info' never count against a filing and are not run here.
--   3.  Emit:
--           • headline accuracy %                                  → §RESULT 1
--           • per-identity table: filings tested and failed        → §RESULT 2
--           • 80/20 Pareto of failing identities                   → §RESULT 3
--           • top-20 violating entities (per-CIK breakdown)        → §RESULT 4
--           • accuracy by sector (modern era ≥ 2010)               → §RESULT 5
--           • accuracy by era (legacy < 2010 / modern ≥ 2010)      → §RESULT 6
--           • coverage gaps — standard_concepts < 50% sample-coverage → §RESULT 7
--
-- A filing is CLEAN when it fails none of the identities.  Only EVALUABLE
-- filings count: those with at least one standardized numeric fact.
--
-- Differences from baseline.json you should expect: the baseline is a dated
-- snapshot of the full history since 1993, the free sample is a five-year
-- window of the current data, and this script reads the published rows.  The
-- rows do not show where a line stands on the printed page, so:
--   • a small gap (see "Small gaps" below) is never counted here, though
--     baseline.json counts one that another figure of the filing settles;
--   • a filed line clears a sum by its amount, its element name and its
--     statement, not by its place on that statement;
--   • a numerator or a line that only the EPS note or the page shows counts
--     only where the filing publishes it as a row of its own (`bridge:...`).
--
-- ----------------------------------------------------------------------------
-- Identity sources (full citation list in docs/accuracy/identities.json)
-- ----------------------------------------------------------------------------
--
--   • Penman, S. (2013). Financial Statement Analysis and Security Valuation, 5e.
--   • Ohlson, J. (1995). "Earnings, Book Values, and Dividends in Equity
--     Valuation." Contemporary Accounting Research.
--   • FASB ASC 210 (Balance Sheet), 220 (Comprehensive Income),
--     230 (Cash Flow), 260 (EPS), 740 (Income Taxes), 810 (Consolidation).
--   • XBRL US-GAAP Calculation Linkbase 2009-2026.
--   • FactSet Fundamentals Methodology v3.4.
--   • Bloomberg PR feed RELIABILITY_CODE convention.
--
-- ----------------------------------------------------------------------------
-- Reproducibility contract — keys, tolerances and severities below are those of
-- docs/accuracy/identities.json; tests/test_accuracy_check_sql.py compares them.
-- ----------------------------------------------------------------------------

SET memory_limit = '4GB';
SET threads = 4;

-- ============================================================================
-- Parameters — override BEFORE `.read`-ing this file to target your tier.
-- Default points at the sample-tier URL.  The sample URL needs no token;
-- paid tiers need a Bearer token loaded via DuckDB's HTTP secrets API.
-- For zero-network reproducibility, save the tables locally and point
-- `valuein_bucket_base` at the folder.
-- ============================================================================

-- Override examples (run BEFORE `.read`-ing this file):
--   -- Free Benchmark tier (needs the free Benchmark token):
--   SET VARIABLE valuein_bucket_base = 'https://data.valuein.biz/v1/sp500';
--
--   -- Pro / Institutional (requires Bearer token via httpfs):
--   SET VARIABLE valuein_bucket_base = 'https://data.valuein.biz/v1/pro';
--   SET VARIABLE valuein_as_of       = '2025-12-31';   -- optional cutoff
--
-- Defaults (no-op if already set by the caller):
SET VARIABLE valuein_bucket_base =
    coalesce(getvariable('valuein_bucket_base'),
             'https://data.valuein.biz/v1/sample');
SET VARIABLE valuein_as_of =
    coalesce(getvariable('valuein_as_of'), 'NULL');

-- ============================================================================
-- Identities — the error-severity rules of docs/accuracy/identities.json.
-- tolerance_mode 'percent': allowed gap as a share of the total being checked;
-- 'absolute': no slack beyond the printed rounding of the figures.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE identities AS
SELECT * FROM (VALUES
    ('bs_01_accounting_equation',                 'absolute', 0.0, 'error'),
    ('bs_02_assets_partition',                    'absolute', 0.0, 'error'),
    ('bs_03_liabilities_partition',               'absolute', 0.0, 'error'),
    ('bs_04_liab_and_equity_eq_assets',           'absolute', 0.0, 'error'),
    ('bs_07_ppe_net',                             'absolute', 0.0, 'error'),
    ('bs_10_part_within_total',                   'absolute', 0.0, 'error'),
    ('eq_01_total_parent_nci',                    'absolute', 0.0, 'error'),
    ('eq_02_parent_common_preferred',             'absolute', 0.0, 'error'),
    ('eq_03_temporary_split',                     'absolute', 0.0, 'error'),
    ('eq_04_liab_temp_equity',                    'absolute', 0.0, 'error'),
    ('is_01_gross_profit',                        'absolute', 0.0, 'error'),
    ('is_04_continuing_ops',                      'absolute', 0.0, 'error'),
    ('is_10_comprehensive_income',                'absolute', 0.0, 'error'),
    ('is_11_comprehensive_income_consolidated',   'absolute', 0.0, 'error'),
    ('is_12_minority_share_sign',                 'absolute', 0.0, 'error'),
    ('is_13_minority_comprehensive_sign',         'absolute', 0.0, 'error'),
    ('eps_01_basic_eps_consistency',              'absolute', 0.0, 'error'),
    ('eps_03_diluted_shares_ge_basic',            'absolute', 0.0, 'error'),
    ('eps_04_share_count_scale',                  'absolute', 0.0, 'error'),
    ('cf_01_big_five',                            'absolute', 0.0, 'error'),
    ('ps_03_fiscal_period_valid',                 'absolute', 0.0, 'error'),
    ('sp_01_total_assets_positive',               'absolute', 0.0, 'error'),
    ('sp_03_cash_nonnegative',                    'absolute', 0.0, 'error'),
    ('sp_06_total_debt_nonnegative',              'absolute', 0.0, 'error'),
    ('sp_07_inventory_nonnegative',               'absolute', 0.0, 'error'),
    ('sp_08_gross_profit_le_revenue',             'absolute', 0.0, 'error'),
    ('sp_09_cogs_nonnegative',                    'absolute', 0.0, 'error'),
    ('sp_11_revenue_floor',                       'percent', 0.01, 'error')
) AS t(identity_key, tolerance_mode, tol, severity);

-- ============================================================================
-- Universe — one row per (S&P 500 company, year of the report date), keyed to
-- the LATEST 10-K / 20-F / 40-F filing for that year.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE sp_members AS
SELECT DISTINCT cik AS entity_id
FROM read_parquet(getvariable('valuein_bucket_base') || '/index_membership')
WHERE index_name = 'SP500';

CREATE OR REPLACE TEMP TABLE companies AS
SELECT cik, name, sector, sic_code
FROM read_parquet(getvariable('valuein_bucket_base') || '/entity');

CREATE OR REPLACE TEMP TABLE universe AS
WITH fy_filings AS (
    SELECT
        f.accession_id, f.entity_id, f.report_date, f.accepted_at, f.is_audited, f.superseded_by,
        ROW_NUMBER() OVER (
            PARTITION BY f.entity_id, EXTRACT(YEAR FROM f.report_date)
            ORDER BY f.accepted_at DESC, f.accession_id DESC
        ) AS rn
    FROM read_parquet(getvariable('valuein_bucket_base') || '/filing') f
    JOIN sp_members s ON s.entity_id = f.entity_id
    WHERE f.form_type IN ('10-K', '20-F', '10-K/A', '20-F/A', '40-F', '40-F/A')
      AND (getvariable('valuein_as_of') = 'NULL'
           OR f.accepted_at::date <= getvariable('valuein_as_of')::date)
)
SELECT accession_id, entity_id, report_date, accepted_at, is_audited, superseded_by
FROM fy_filings WHERE rn = 1;

-- ============================================================================
-- Facts — one read of the fact table: every row of the universe filings, plus
-- the fiscal-year revenue, cost and operating-income lines of the same
-- companies' other filings (sp_11 reads its floor across filings).
--
-- `stands_for_line` is FALSE for a row without a standard name whose tag or
-- data_quality says that it stands for no line of the statements' main sums: it
-- sets no rounding unit and fills no column.  `own_line` marks a line the
-- company shows that no concept carries (its own element, `ext:`, or a line read
-- from the page, `...:line:...`): it can explain a sum that fails.
--
-- `span` puts a year (300-400 days) in class 0 and a quarter (75-105 days) in
-- class 1; any other length is its own day count.  Two income-statement lines
-- are compared only at the same span.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE facts AS
SELECT
    f.entity_id, f.accession_id, f.period_end,
    coalesce(f.fiscal_period, '')  AS fp,
    f.concept, f.standard_concept, f.unit, f.numeric_value AS v,
    -- Where one line has several durations in a period, the year is read, then the quarter.
    CASE WHEN f.priority = 1 AND row_number() OVER (
             PARTITION BY f.entity_id, f.accession_id, f.period_end, coalesce(f.fiscal_period, ''), f.standard_concept, f.priority
             ORDER BY CASE WHEN f.period_span_days BETWEEN 300 AND 400 THEN 0
                           WHEN f.period_span_days BETWEEN 75 AND 105  THEN 1
                           ELSE f.period_span_days END NULLS LAST, f.unit DESC, f.numeric_value DESC) = 1
         THEN 1 ELSE 0 END         AS priority,
    f.period_start IS NULL         AS is_instant,
    f.data_quality,
    f.standard_concept IS DISTINCT FROM 'Other'
        OR (f.concept NOT LIKE 'ext:%' AND f.concept NOT LIKE '%:line:%' AND f.concept NOT LIKE '%@%'
            AND coalesce(f.data_quality, '') NOT IN
                ('ex27_other_line', 'ex27_wrong', 'filed_other_line', 'filed_wrong'))         AS stands_for_line,
    (f.concept LIKE 'ext:%' OR f.concept LIKE '%:line:%') AND f.concept NOT LIKE '%@%'
        AND coalesce(f.data_quality, '') NOT IN
            ('ex27_other_line', 'ex27_wrong', 'filed_other_line', 'filed_wrong', 'withdrawn') AS own_line,
    CASE WHEN f.concept LIKE 'ext:%' THEN f.statement_type
         WHEN f.concept LIKE '%:line:%' THEN CASE split_part(f.concept, ':', 3)
              WHEN 'bs' THEN 'balance_sheet' WHEN 'is' THEN 'income' WHEN 'cf' THEN 'cash_flow'
              WHEN 'ci' THEN 'comprehensive_income' ELSE split_part(f.concept, ':', 3) END
    END                            AS statement,
    f.is_cumulative, f.derivation_type, f.period_span_days,
    CASE WHEN f.period_span_days BETWEEN 300 AND 400 THEN 0
         WHEN f.period_span_days BETWEEN 75 AND 105  THEN 1
         ELSE f.period_span_days END AS span,
    u.accession_id IS NOT NULL     AS in_universe
FROM read_parquet(getvariable('valuein_bucket_base') || '/fact') f
JOIN sp_members s ON s.entity_id = f.entity_id
LEFT JOIN universe u ON u.accession_id = f.accession_id AND u.entity_id = f.entity_id
WHERE (u.accession_id IS NOT NULL
       OR (f.fiscal_period = 'FY'
           AND (getvariable('valuein_as_of') = 'NULL'
                OR f.accepted_at::date <= getvariable('valuein_as_of')::date)
           AND (f.standard_concept IN ('TotalRevenue', 'CostOfRevenue', 'OperatingIncome')
                OR f.concept IN ('us-gaap:SalesRevenueGoodsNet', 'us-gaap:SalesRevenueServicesNet',
                                 'us-gaap:OperatingLeaseLeaseIncome',
                                 'us-gaap:OperatingLeasesIncomeStatementLeaseRevenue'))));

-- ============================================================================
-- Pivot — one row per (filing, period_end, fiscal_period).  A filing reports
-- several periods (a 10-K repeats earlier years), so each period is tested on
-- its own.  Where a filing tags one concept with several XBRL tags,
-- `priority = 1` marks the row the dataset elects; the pivot reads only that
-- row, the same one SDK and API queries should read.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE fact_pivot AS
SELECT
    row_number() OVER ()  AS pid,
    f.entity_id, f.accession_id, f.period_end, f.fp,
    MAX(f.period_span_days) FILTER (WHERE NOT f.is_cumulative) AS period_span_days,
    -- Balance sheet
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalAssets'                THEN f.v END) AS total_assets,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalLiabilities'           THEN f.v END) AS total_liabilities,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalLiabilitiesAndEquity'  THEN f.v END) AS total_liab_and_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ParentEquity'               THEN f.v END) AS parent_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalEquity'                THEN f.v END) AS total_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TemporaryEquity'            THEN f.v END) AS temp_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'CurrentAssets'              THEN f.v END) AS current_assets,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalNoncurrentAssets'      THEN f.v END) AS noncurrent_assets,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalCurrentLiabilities'    THEN f.v END) AS current_liabilities,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalNoncurrentLiabilities' THEN f.v END) AS noncurrent_liabilities,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'CashAndEquivalents'         THEN f.v END) AS cash,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'Inventory'                  THEN f.v END) AS inventory,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalDebt'                  THEN f.v END) AS total_debt,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'PPENet'                     THEN f.v END) AS ppe_net,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'PPEGross'                   THEN f.v END) AS ppe_gross,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'AccumulatedDepreciation'    THEN f.v END) AS accum_dep,
    -- Income statement
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalRevenue'               THEN f.v END) AS revenue,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'CostOfRevenue'              THEN f.v END) AS cogs,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'GrossProfit'                THEN f.v END) AS gross_profit,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'PretaxIncome'               THEN f.v END) AS pretax_income,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'IncomeTaxExpense'           THEN f.v END) AS tax_expense,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'IncomeContinuingOps'        THEN f.v END) AS income_cont_ops,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'IncomeContinuingOpsIncludingNCI'   THEN f.v END) AS income_cont_ops_incl_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'DiscontinuedOpsIncome'             THEN f.v END) AS discontinued_ops,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'DiscontinuedOpsIncomeIncludingNCI' THEN f.v END) AS discontinued_ops_incl_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncome'                  THEN f.v END) AS net_income,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncomeIncludingNCI'      THEN f.v END) AS net_income_incl_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncomeNCI'               THEN f.v END) AS net_income_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncomeToCommon'          THEN f.v END) AS net_income_to_common,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'OtherComprehensiveIncome'   THEN f.v END) AS oci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ComprehensiveIncome'        THEN f.v END) AS comp_income,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'OtherComprehensiveIncomeIncludingNCI' THEN f.v END) AS oci_incl_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ComprehensiveIncomeIncludingNCI'      THEN f.v END) AS comp_income_incl_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'EPSBasic'                   THEN f.v END) AS eps_basic,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'WeightedAvgSharesBasic'     THEN f.v END) AS was_basic,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'WeightedAvgSharesDiluted'   THEN f.v END) AS was_diluted,
    -- Cash flow, share counts and minority shares
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'CommonSharesOutstanding'                THEN f.v END) AS shares_outstanding,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ComprehensiveIncomeNCI'                 THEN f.v END) AS comp_income_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetChangeInCash'                        THEN f.v END) AS net_change_cash,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'OperatingCashFlow'                      THEN f.v END) AS cfo,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'InvestingCashFlow'                      THEN f.v END) AS cfi,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'FinancingCashFlow'                      THEN f.v END) AS cff,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'FXEffectOnCash'                         THEN f.v END) AS fx_effect,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetCashFlowDiscontinued'                THEN f.v END) AS cf_discontinued,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetCashFlowOther'                       THEN f.v END) AS cf_other,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'IncomeTaxExpense'                       THEN f.span END) AS tax_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'IncomeContinuingOps'                    THEN f.span END) AS cont_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ComprehensiveIncome'                    THEN f.span END) AS comp_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'OtherComprehensiveIncome'               THEN f.span END) AS oci_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ComprehensiveIncomeIncludingNCI'        THEN f.span END) AS comp_incl_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncomeIncludingNCI'                  THEN f.span END) AS net_incl_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'OtherComprehensiveIncomeIncludingNCI'   THEN f.span END) AS oci_incl_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncomeNCI'                           THEN f.span END) AS nci_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ComprehensiveIncomeNCI'                 THEN f.span END) AS comp_nci_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncomeToCommon'                      THEN f.span END) AS to_common_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'WeightedAvgSharesBasic'                 THEN f.span END) AS was_basic_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'WeightedAvgSharesDiluted'               THEN f.span END) AS was_diluted_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetChangeInCash'                        THEN f.span END) AS cash_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'OperatingCashFlow'                      THEN f.span END) AS cfo_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'InvestingCashFlow'                      THEN f.span END) AS cfi_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'FinancingCashFlow'                      THEN f.span END) AS cff_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'FXEffectOnCash'                         THEN f.span END) AS fx_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetCashFlowDiscontinued'                THEN f.span END) AS cfd_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetCashFlowOther'                       THEN f.span END) AS cfx_span,
    -- The three terms of the tax bridge all come from a financial data schedule (exhibit 27)
    bool_and(f.concept LIKE 'fds%') FILTER (WHERE f.priority = 1 AND f.standard_concept IN
             ('PretaxIncome', 'IncomeTaxExpense', 'IncomeContinuingOps')) AS tax_bridge_from_schedule,
    -- Span class of the lines that are compared with another flow line
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalRevenue'               THEN f.span END) AS revenue_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'CostOfRevenue'              THEN f.span END) AS cogs_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'GrossProfit'                THEN f.span END) AS gross_profit_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'PretaxIncome'               THEN f.span END) AS pretax_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NetIncome'                  THEN f.span END) AS net_income_span,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'EPSBasic'                   THEN f.span END) AS eps_basic_span,
    -- Property lines a filer may show beside the depreciable gross balance (bs_07)
    MAX(CASE WHEN f.concept IN ('us-gaap:Land', 'us-gaap:LandAndLandImprovements')     THEN f.v END) AS ppe_land,
    MAX(CASE WHEN f.concept LIKE 'us-gaap:ConstructionInProgress%'                     THEN f.v END) AS ppe_cip,
    MAX(CASE WHEN f.concept = 'us-gaap:PropertyPlantAndEquipmentOtherNet'              THEN f.v END) AS ppe_other_net,
    MAX(CASE WHEN f.concept IN ('us-gaap:FinanceLeaseRightOfUseAsset',
                                'us-gaap:FinanceLeaseRightOfUseAssetAfterAccumulatedAmortization')
             THEN f.v END) AS ppe_fin_lease,
    -- Revenue lines for sp_11: the largest revenue tag, and the one sales or lease line
    MAX(CASE WHEN f.standard_concept = 'TotalRevenue'                                  THEN f.v END) AS revenue_max,
    MAX(CASE WHEN f.concept = 'us-gaap:SalesRevenueGoodsNet'                           THEN f.v END) AS goods_line,
    MAX(CASE WHEN f.concept = 'us-gaap:SalesRevenueServicesNet'                        THEN f.v END) AS services_line,
    MAX(CASE WHEN f.concept = 'us-gaap:OperatingLeaseLeaseIncome'                      THEN f.v END) AS lease_line,
    MAX(CASE WHEN f.concept = 'us-gaap:OperatingLeasesIncomeStatementLeaseRevenue'     THEN f.v END) AS lease_line_old
FROM facts f
WHERE f.in_universe AND f.stands_for_line
GROUP BY f.entity_id, f.accession_id, f.period_end, f.fp;

-- ============================================================================
-- Bridge lines — other lines the SAME filing reports for the SAME period that
-- the descriptions in identities.json name as a legitimate part of an equation
-- (redeemable equity, equity-method income, an excise-tax line, ...).  A bridge
-- can only clear a filing, and only with a filed amount.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE bridge AS
WITH tagged AS (
    SELECT f.entity_id, f.accession_id, f.period_end, f.fp, f.v, f.span,
           f.concept = 'us-gaap:ExciseAndSalesTaxes' AS is_excise,
           unnest([
               CASE WHEN f.standard_concept = 'TotalRevenue' THEN 'revenue_tag' END,
               CASE WHEN f.concept IN ('us-gaap:SalesRevenueGoodsNet', 'us-gaap:SalesRevenueServicesNet')
                    THEN 'sales_line' END,
               CASE WHEN f.concept LIKE 'us-gaap:ExciseAndSalesTaxes%' OR f.concept LIKE 'us-gaap:ExciseTaxes%'
                    THEN 'excise_line' END,
               CASE WHEN f.standard_concept = 'EquityMethodIncome' THEN 'equity_method' END,
               CASE WHEN f.unit = 'USD' AND regexp_matches(f.concept,
                         '^us-gaap:(TemporaryEquity(CarryingAmount[A-Za-z]*|RedemptionValue|FairValue|ValueExcludingAdditionalPaidInCapital)'
                         || '|RedeemableNoncontrollingInterestEquity(Common|Preferred|Other)?(CarryingAmount|FairValue|RedemptionValue)'
                         || '|Redeemable(Convertible)?PreferredStock(CarryingAmount|Value))$')
                    THEN 'mezzanine' END,
               CASE WHEN f.unit = 'USD' AND f.concept IN (
                         'us-gaap:CostOfGoodsAndServicesSoldDepreciation',
                         'us-gaap:CostOfGoodsAndServicesSoldAmortization',
                         'us-gaap:CostOfGoodsAndServicesSoldDepreciationAndAmortization',
                         'us-gaap:CostOfGoodsSoldDepreciation',
                         'us-gaap:CostOfGoodsSoldAmortization',
                         'us-gaap:CostOfGoodsSoldDepreciationAndAmortization',
                         'us-gaap:CostOfGoodsSoldDepreciationDepletionAndAmortization',
                         'us-gaap:CostOfServicesDepreciation',
                         'us-gaap:CostOfServicesAmortization',
                         'us-gaap:CostOfServicesDepreciationAndAmortization',
                         'us-gaap:ExciseAndSalesTaxes',
                         'us-gaap:RestructuringCharges',
                         'us-gaap:RestructuringSettlementAndImpairmentProvisions',
                         'us-gaap:RestructuringCostsAndAssetImpairmentCharges',
                         'us-gaap:RestructuringCosts',
                         'us-gaap:RestructuringAndRelatedCostIncurredCost') THEN 'cost_line' END,
               CASE WHEN f.unit = 'USD' AND f.concept IN (
                         'us-gaap:UndistributedEarningsLossAllocatedToParticipatingSecuritiesBasic',
                         'us-gaap:ParticipatingSecuritiesDistributedAndUndistributedEarningsLossBasic',
                         'us-gaap:ParticipatingSecuritiesDistributedAndUndistributedEarnings',
                         'us-gaap:UndistributedEarningsAllocatedToParticipatingSecurities',
                         'us-gaap:UndistributedContinuingOperationEarningsLossAllocationToParticipatingSecuritiesBasic',
                         'bridge:EarningsAllocatedToParticipatingSecurities')
                    THEN 'participating' END,
               CASE WHEN f.unit = 'USD' AND f.concept = 'bridge:NetIncomeAllocatedToCommon' THEN 'note_numerator' END,
               CASE WHEN f.concept = 'bridge:EPSReductionParticipatingSecurities' THEN 'eps_reduction' END,
               CASE WHEN f.concept = 'bridge:EPSShareCountUnit' THEN 'note_share_unit' END,
               CASE WHEN f.concept = 'bridge:EPSIncomeUnit' THEN 'note_income_unit' END,
               CASE WHEN f.concept = 'us-gaap:IncomeLossFromContinuingOperationsPerBasicShare' THEN 'eps_continuing' END,
               CASE WHEN f.concept IN ('us-gaap:IncomeLossFromDiscontinuedOperationsNetOfTaxPerBasicShare',
                                       'us-gaap:DiscontinuedOperationIncomeLossFromDiscontinuedOperationNetOfTaxPerBasicShare')
                    THEN 'eps_discontinued' END,
               CASE WHEN f.unit = 'shares' AND regexp_matches(f.concept, 'ParticipatingSecurit')
                         AND NOT regexp_matches(f.concept, 'Incremental|Diluted') THEN 'participating_shares' END,
               CASE WHEN f.unit = 'USD' AND regexp_matches(f.concept, '^ifrs-full:.*(Preference|PreferredShare).*Dividend|^ifrs-full:.*Dividends?.*Preference')
                    THEN 'preference_dividends' END,
               CASE WHEN f.unit = 'USD' AND f.concept = 'bridge:PropertyStatedNet' THEN 'ppe_printed_lines' END,
               CASE WHEN f.unit = 'USD' AND f.concept = 'us-gaap:NetIncomeLossAvailableToCommonStockholdersDiluted'
                    THEN 'net_income_diluted' END,
               CASE WHEN f.unit = 'USD' AND f.concept IN (
                         'us-gaap:CapitalLeasesLesseeBalanceSheetAssetsByMajorClassAccumulatedDeprecation',
                         'us-gaap:CapitalLeasesLesseeBalanceSheetAssetsByMajorClassPropertyPlantAndEquipmentOtherAccumulatedDepreciation',
                         'us-gaap:FinanceLeaseRightOfUseAssetAccumulatedAmortization',
                         'us-gaap:PropertyPlantAndEquipmentOtherAccumulatedDepreciation',
                         'us-gaap:PublicUtilitiesPropertyPlantAndEquipmentAccumulatedDepreciation')
                    THEN 'ppe_contra' END,
               CASE WHEN f.unit = 'USD' AND f.concept IN (
                         'us-gaap:DisposalGroupIncludingDiscontinuedOperationPropertyPlantAndEquipment',
                         'us-gaap:DisposalGroupIncludingDiscontinuedOperationPropertyPlantAndEquipmentNet',
                         'us-gaap:DisposalGroupIncludingDiscontinuedOperationPropertyPlantAndEquipmentNoncurrent',
                         'us-gaap:DisposalGroupIncludingDiscontinuedOperationPropertyPlantAndEquipmentCurrent',
                         'us-gaap:AssetsHeldForSalePropertyPlantAndEquipment') THEN 'ppe_held_for_sale' END,
               CASE WHEN f.unit = 'USD' AND f.concept IN (
                         'us-gaap:GainLossOnSaleOfProperties',
                         'us-gaap:GainLossOnSaleOfPropertiesNetOfApplicableIncomeTaxes',
                         'us-gaap:GainLossOnSaleOfPropertiesBeforeApplicableIncomeTaxes',
                         'us-gaap:GainLossOnSaleOfProperty',
                         'us-gaap:GainsLossesOnSalesOfInvestmentRealEstate',
                         'us-gaap:GainsLossesOnSalesOfOtherRealEstate',
                         'us-gaap:GainLossOnDispositionOfAssets',
                         'us-gaap:GainLossOnDispositionOfAssets1') THEN 'property_gain' END
           ]) AS kind
    FROM facts f
    WHERE f.in_universe AND f.v IS NOT NULL
)
SELECT DISTINCT p.pid, t.kind, t.v, t.span, t.is_excise
FROM tagged t
JOIN fact_pivot p ON p.entity_id = t.entity_id AND p.accession_id = t.accession_id
                 AND p.period_end = t.period_end AND p.fp = t.fp
WHERE t.kind IS NOT NULL;

-- ============================================================================
-- Equity pivot — one row per (filing, balance-sheet date, currency) for the
-- eq_* identities.  Their only slack is the filing's own rounding: round_unit
-- is the largest power of ten (up to one million) that divides every amount
-- the filing reports for that date, over the rows chosen for a line.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE equity_pivot AS
SELECT
    f.entity_id, f.accession_id, f.period_end, f.unit,
    CASE WHEN bool_and(f.v % 1000000 = 0) THEN 1000000
         WHEN bool_and(f.v % 100000  = 0) THEN 100000
         WHEN bool_and(f.v % 10000   = 0) THEN 10000
         WHEN bool_and(f.v % 1000    = 0) THEN 1000
         WHEN bool_and(f.v % 100     = 0) THEN 100
         WHEN bool_and(f.v % 10      = 0) THEN 10
         ELSE 1 END AS round_unit,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalEquity'                     THEN f.v END) AS total_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'ParentEquity'                    THEN f.v END) AS parent_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'NoncontrollingInterest'          THEN f.v END) AS noncontrolling_interest,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'CommonEquity'                    THEN f.v END) AS common_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'PreferredEquity'                 THEN f.v END) AS preferred_equity,
    coalesce(bool_or(f.priority = 1 AND f.standard_concept = 'PreferredEquity'
                     AND f.derivation_type = 'preferred_par_only'), FALSE)                                AS preferred_par_only,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TemporaryEquity'                 THEN f.v END) AS temporary_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TemporaryParentEquity'           THEN f.v END) AS temporary_parent_equity,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TemporaryNoncontrollingInterest' THEN f.v END) AS temporary_nci,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalLiabilities'                THEN f.v END) AS total_liabilities,
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalLiabilitiesAndEquity'       THEN f.v END) AS total_liab_and_equity,
    -- eq_02: the tag of the common equity, and a total equity that was computed and so proves nothing
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'CommonEquity'                    THEN f.concept END) AS common_concept,
    coalesce(bool_or(f.priority = 1 AND f.standard_concept = 'TotalEquity'
                     AND f.data_quality IN ('equity_bridge', 'equity_corrected')), FALSE)   AS total_equity_computed
FROM facts f
WHERE f.in_universe AND f.stands_for_line AND f.is_instant AND f.v IS NOT NULL AND regexp_matches(f.unit, '^[A-Z]{3}$')
GROUP BY f.entity_id, f.accession_id, f.period_end, f.unit;

-- ============================================================================
-- Revenue floor (sp_11) — per company and fiscal year, across filings: the
-- smallest operating income and the smallest positive cost of revenue.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE revenue_floor AS
WITH by_filing AS (
    SELECT f.entity_id, f.accession_id, f.period_end,
           MAX(f.period_span_days) FILTER (WHERE NOT f.is_cumulative)                            AS period_span_days,
           MAX(CASE WHEN f.standard_concept = 'TotalRevenue'               THEN f.v END)         AS revenue_max,
           MIN(CASE WHEN f.standard_concept = 'OperatingIncome'            THEN f.v END)         AS income_min,
           MIN(CASE WHEN f.standard_concept = 'CostOfRevenue' AND f.v > 0  THEN f.v END)         AS cost_min,
           MAX(CASE WHEN f.concept = 'us-gaap:SalesRevenueGoodsNet'        THEN f.v END)         AS goods_line,
           MAX(CASE WHEN f.concept = 'us-gaap:SalesRevenueServicesNet'     THEN f.v END)         AS services_line,
           MAX(CASE WHEN f.concept = 'us-gaap:OperatingLeaseLeaseIncome'   THEN f.v END)         AS lease_line,
           MAX(CASE WHEN f.concept = 'us-gaap:OperatingLeasesIncomeStatementLeaseRevenue' THEN f.v END) AS lease_line_old
    FROM facts f
    WHERE f.fp = 'FY'
    GROUP BY f.entity_id, f.accession_id, f.period_end
)
SELECT entity_id, period_end,
       MAX(revenue_max)                              AS revenue_max,
       MIN(income_min)                               AS income_min,
       MIN(cost_min)                                 AS cost_min,
       greatest(MIN(income_min), coalesce(MIN(cost_min), 0)) AS floor_value,
       bool_or(coalesce(goods_line, 0) <> 0)         AS goods_filed,
       bool_or(coalesce(services_line, 0) <> 0)      AS services_filed,
       MIN(coalesce(goods_line, services_line))      AS sales_line_min,
       bool_or(coalesce(lease_line, 0) <> 0)         AS lease_filed,
       bool_or(coalesce(lease_line_old, 0) <> 0)     AS lease_old_filed,
       MIN(coalesce(lease_line, lease_line_old))     AS lease_line_min
FROM by_filing
WHERE period_span_days IS NULL OR period_span_days BETWEEN 300 AND 400
GROUP BY entity_id, period_end;

-- ============================================================================
-- Rounding — a printed figure is known to half of its unit.  The unit is the
-- largest power of ten that divides it, but never coarser than one million or
-- than leaves five digits (5,000,000,000 is read as known to the million).  A sum
-- is allowed half a unit of each figure in it.
-- ============================================================================

CREATE OR REPLACE TEMP MACRO printed_unit(v) AS
    CASE WHEN v IS NULL OR round(abs(v)) = 0 THEN 0::DOUBLE
         ELSE power(10, least(length(round(abs(v))::HUGEINT::VARCHAR)
                              - length(rtrim(round(abs(v))::HUGEINT::VARCHAR, '0')),
                              greatest(6, length(round(abs(v))::HUGEINT::VARCHAR) - 4)))::DOUBLE END;

CREATE OR REPLACE TEMP MACRO rounding(figures) AS
    0.01 + 0.5 * coalesce(list_sum(list_transform(figures, lambda x: printed_unit(x))), 0);

-- ============================================================================
-- Checks — one row per (identity, filing, period) that has every input the
-- identity needs, with failed = TRUE / FALSE.  A filing without the inputs is
-- not tested on that identity; RESULT 2 shows how many filings were.
--
-- What every rule follows:
--   • the gap must exceed the tolerance, which for most rules is the printed
--     rounding of the figures;
--   • a gap of 10,000 or less in currency units is no failure (the floor cf_01's
--     description names for every rule; not the EPS, share-count or eq_ rules);
--   • terms that are compared cover the same span (a year, a quarter), else the
--     period is not tested.
--
-- Small gaps: six descriptions list a gap up to a stated size as a warning, not a
-- failure, when no line of the filing explains it.  Those sizes are written where
-- the rule is, in `candidates.small`.
--
-- The sums that a filed line may explain are checked in two steps: each rule
-- writes the ways its sum can be read (`candidates`) and the lines that may be a
-- term of it (`terms`); one statement after the rules decides.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE checks (
    identity_key VARCHAR, severity VARCHAR, entity_id VARCHAR, accession_id VARCHAR, period_end DATE, failed BOOLEAN
);

-- gap = the published total less the sum of the figures in `figures`; small = the largest gap that is only a warning;
-- span = the span class a term must have (NULL: a balance, or unknown).
CREATE OR REPLACE TEMP TABLE candidates (
    identity_key VARCHAR, pid BIGINT, gap DOUBLE, figures DOUBLE[], small DOUBLE, span BIGINT
);

-- A filed amount that may be a term of a failed sum.  pairs: two such lines together may explain it.
CREATE OR REPLACE TEMP TABLE terms (identity_key VARCHAR, pid BIGINT, v DOUBLE, span BIGINT, pairs BOOLEAN);

-- The lines a company shows that no concept carries, per period.
CREATE OR REPLACE TEMP TABLE own_lines AS
SELECT DISTINCT p.pid, f.statement, f.concept, f.v, f.span
FROM facts f
JOIN fact_pivot p ON p.entity_id = f.entity_id AND p.accession_id = f.accession_id
                 AND p.period_end = f.period_end AND p.fp = f.fp
WHERE f.in_universe AND f.own_line AND f.v IS NOT NULL AND f.v <> 0;

-- Filed tags without a standard name, for the rules that name what such a line may be.
CREATE OR REPLACE TEMP TABLE other_tags AS
SELECT DISTINCT p.pid, f.concept, f.unit, f.v, f.span
FROM facts f
JOIN fact_pivot p ON p.entity_id = f.entity_id AND p.accession_id = f.accession_id
                 AND p.period_end = f.period_end AND p.fp = f.fp
WHERE f.in_universe AND f.standard_concept = 'Other' AND f.stands_for_line AND f.v IS NOT NULL AND f.v <> 0
  AND f.concept NOT LIKE '%:line:%';

-- bs_01 — Assets = Liabilities + TemporaryEquity + Equity   (FASB ASC 210-10; Penman §8.1)
-- TemporaryEquity is a term wherever it is published.  A filed line between liabilities and equity that no concept carries
-- is a term too where it closes the sum.  Small gap: 0.5 % of total assets.
INSERT INTO candidates
SELECT i.identity_key, p.pid,
       p.total_assets - (p.total_liabilities + p.total_equity + coalesce(p.temp_equity, 0)),
       [p.total_assets, p.total_liabilities, p.total_equity, p.temp_equity],
       0.005 * abs(p.total_assets), NULL
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_01_accounting_equation'
WHERE p.total_assets IS NOT NULL AND p.total_liabilities IS NOT NULL AND p.total_equity IS NOT NULL;

INSERT INTO terms
WITH mezzanine AS (
    SELECT DISTINCT b.pid, b.v FROM bridge b JOIN other_tags o ON o.pid = b.pid AND o.v = b.v WHERE b.kind = 'mezzanine'
)
SELECT 'bs_01_accounting_equation', pid, v, NULL, FALSE FROM mezzanine
UNION ALL
SELECT 'bs_01_accounting_equation', pid, sum(v), NULL, FALSE FROM mezzanine GROUP BY pid
UNION ALL
SELECT 'bs_01_accounting_equation', pid, v, NULL, FALSE FROM own_lines WHERE statement = 'balance_sheet';

-- bs_02 — CurrentAssets + NoncurrentAssets = TotalAssets   (FASB ASC 210-10-45)
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       abs(p.total_assets - (p.current_assets + p.noncurrent_assets))
           > greatest(10000, rounding([p.total_assets, p.current_assets, p.noncurrent_assets]))
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_02_assets_partition'
WHERE p.total_assets IS NOT NULL AND p.current_assets IS NOT NULL AND p.noncurrent_assets IS NOT NULL;

-- bs_03 — CurrentLiabilities + NoncurrentLiabilities = TotalLiabilities
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       abs(p.total_liabilities - (p.current_liabilities + p.noncurrent_liabilities))
           > greatest(10000, rounding([p.total_liabilities, p.current_liabilities, p.noncurrent_liabilities]))
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_03_liabilities_partition'
WHERE p.total_liabilities IS NOT NULL AND p.current_liabilities IS NOT NULL AND p.noncurrent_liabilities IS NOT NULL;

-- bs_04 — the filed "Total liabilities and equity" line = TotalAssets
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       abs(p.total_liab_and_equity - p.total_assets)
           > greatest(10000, rounding([p.total_liab_and_equity, p.total_assets]))
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_04_liab_and_equity_eq_assets'
WHERE p.total_assets IS NOT NULL AND p.total_liab_and_equity IS NOT NULL;

-- bs_07 — PPENet = PPEGross - AccumulatedDepreciation
-- Also holds when filed land, construction in progress, other net property or finance-lease assets (any combination),
-- a second accumulated-depreciation line, a held-for-sale property line, the printed lines between gross and net
-- (`bridge:PropertyStatedNet`), or one or two lines no concept carries close the gap.  Small gap: 1 % of gross.
INSERT INTO candidates
WITH pick AS (
    SELECT a.x AS land, b.x AS cip, c.x AS other_net, d.x AS fin_lease
    FROM (VALUES (0), (1)) a(x), (VALUES (0), (1)) b(x), (VALUES (0), (1)) c(x), (VALUES (0), (1)) d(x)
)
SELECT DISTINCT i.identity_key, p.pid,
       p.ppe_net - (p.ppe_gross - abs(p.accum_dep) + k.land * coalesce(p.ppe_land, 0) + k.cip * coalesce(p.ppe_cip, 0)
                    + k.other_net * coalesce(p.ppe_other_net, 0) + k.fin_lease * coalesce(p.ppe_fin_lease, 0)),
       [p.ppe_net, p.ppe_gross, p.accum_dep, k.land * p.ppe_land, k.cip * p.ppe_cip,
        k.other_net * p.ppe_other_net, k.fin_lease * p.ppe_fin_lease],
       0.01 * abs(p.ppe_gross), NULL
FROM fact_pivot p CROSS JOIN pick k
JOIN identities i ON i.identity_key = 'bs_07_ppe_net'
WHERE p.ppe_net IS NOT NULL AND p.ppe_gross IS NOT NULL AND p.accum_dep IS NOT NULL;

INSERT INTO terms
SELECT 'bs_07_ppe_net', pid, v, NULL, TRUE FROM own_lines WHERE statement = 'balance_sheet'
UNION ALL
SELECT 'bs_07_ppe_net', pid, v, NULL, TRUE FROM bridge WHERE kind IN ('ppe_contra', 'ppe_held_for_sale', 'ppe_printed_lines')
UNION ALL
SELECT 'bs_07_ppe_net', pid, v, NULL, TRUE FROM other_tags
WHERE unit = 'USD' AND regexp_matches(concept, '^us-gaap:(NuclearFuel|PropertyPlantAndEquipment.*(HeldForSale|HeldForUse)|RealEstateHeldforsale|PropertyHeldForSale)');

-- bs_10 — no part of a balance sheet is larger than its total
INSERT INTO checks
WITH parts AS (
    SELECT pid, total_assets AS total, unnest([current_assets, noncurrent_assets, cash, inventory, ppe_net]) AS part
    FROM fact_pivot WHERE total_assets IS NOT NULL
    UNION ALL
    SELECT pid, total_liabilities, unnest([current_liabilities, noncurrent_liabilities])
    FROM fact_pivot WHERE total_liabilities IS NOT NULL
),
tested AS (
    SELECT pid, bool_or(part - total > greatest(10000, rounding([part, total]))) AS failed
    FROM parts WHERE part IS NOT NULL GROUP BY pid
)
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, t.failed
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_10_part_within_total'
JOIN tested t ON t.pid = p.pid;

-- eq_01 — TotalEquity = ParentEquity + NoncontrollingInterest   (slack: 2 rounding units of the filing)
-- Also holds when a third class of permanent equity (the published PreferredEquity of a subsidiary, the IFRS other equity
-- interest, the appropriated earnings of a consolidated fund, or a printed line no concept carries) closes it.
INSERT INTO checks
WITH third AS (
    SELECT q.entity_id, q.accession_id, q.period_end, q.unit, q.preferred_equity AS v, FALSE AS either_sign
    FROM equity_pivot q WHERE q.preferred_equity > 0
    UNION ALL
    -- a filed line may be shown as a deduction and filed positive, so either sign may close the sum
    SELECT f.entity_id, f.accession_id, f.period_end, f.unit, f.v, TRUE
    FROM facts f
    WHERE f.in_universe AND f.is_instant
      AND (f.own_line AND f.statement = 'balance_sheet'
           OR f.stands_for_line AND (f.concept = 'ifrs-full:OtherEquityInterest'
                                     OR f.concept LIKE 'us-gaap:RetainedEarningsAppropriated%'
                                     OR f.standard_concept = 'Other'
                                        AND regexp_matches(f.concept, '^us-gaap:[A-Za-z]*Equity$')))
),
closed AS (
    SELECT DISTINCT q.entity_id, q.accession_id, q.period_end, q.unit
    FROM equity_pivot q
    JOIN third t ON t.entity_id = q.entity_id AND t.accession_id = q.accession_id AND t.period_end = q.period_end AND t.unit = q.unit
    WHERE abs(q.total_equity - (q.parent_equity + q.noncontrolling_interest + t.v)) <= 2 * q.round_unit
       OR t.either_sign
          AND abs(abs(q.total_equity - (q.parent_equity + q.noncontrolling_interest)) - abs(t.v)) <= 2 * q.round_unit
)
SELECT i.identity_key, i.severity, q.entity_id, q.accession_id, q.period_end,
       abs(q.total_equity - (q.parent_equity + q.noncontrolling_interest)) > i.tol + 2 * q.round_unit
       AND c.accession_id IS NULL
FROM equity_pivot q
JOIN identities i ON i.identity_key = 'eq_01_total_parent_nci'
LEFT JOIN closed c ON c.entity_id = q.entity_id AND c.accession_id = q.accession_id AND c.period_end = q.period_end AND c.unit = q.unit
WHERE q.total_equity IS NOT NULL AND q.parent_equity IS NOT NULL AND q.noncontrolling_interest IS NOT NULL;

-- eq_02 — ParentEquity = CommonEquity + PreferredEquity   (not tested when only the par value of the preferred is known)
-- Not failed when the parent's equity is the common equity and the filing shows the preferred outside it: the filed
-- TotalEquity leaves it out (and the liabilities side does not contradict that), the common line is that of the exhibit 27
-- utility schedule, or the balance sheet prints a redeemable preferred stock of the same amount on a line of its own.
INSERT INTO checks
WITH redeemable AS (
    SELECT DISTINCT f.entity_id, f.accession_id, f.period_end, f.unit, f.v
    FROM facts f
    WHERE f.in_universe AND f.is_instant
      AND (f.own_line AND regexp_matches(lower(f.concept), 'redeemable.*preferred|preferred.*redeemable|redeemablepreferred')
           OR regexp_matches(f.concept, '^us-gaap:(TemporaryEquity[A-Za-z]*|Redeemable(Convertible)?PreferredStock[A-Za-z]*)$'))
)
SELECT i.identity_key, i.severity, q.entity_id, q.accession_id, q.period_end,
       abs(q.parent_equity - (q.common_equity + q.preferred_equity)) > i.tol + 2 * q.round_unit
       AND NOT coalesce(
               abs(q.parent_equity - q.common_equity) <= 2 * q.round_unit
           AND (q.common_concept = 'fdsut:TOTAL-COMMON-STOCKHOLDERS-EQ'
                OR r.accession_id IS NOT NULL
                OR (q.total_equity IS NOT NULL AND NOT q.total_equity_computed
                    AND abs(q.total_equity - (q.parent_equity + coalesce(q.noncontrolling_interest, 0))) <= 2 * q.round_unit
                    AND (q.total_liab_and_equity IS NULL OR q.total_liabilities IS NULL
                         OR abs(q.total_liab_and_equity - (q.total_liabilities + q.parent_equity
                                + coalesce(q.noncontrolling_interest, 0) + q.preferred_equity)) <= 2 * q.round_unit))), FALSE)
FROM equity_pivot q
JOIN identities i ON i.identity_key = 'eq_02_parent_common_preferred'
LEFT JOIN redeemable r ON r.entity_id = q.entity_id AND r.accession_id = q.accession_id AND r.period_end = q.period_end
     AND r.unit = q.unit AND r.v = q.preferred_equity
WHERE q.parent_equity IS NOT NULL AND q.common_equity IS NOT NULL AND q.preferred_equity IS NOT NULL
  AND NOT q.preferred_par_only;

-- eq_03 — TemporaryEquity = TemporaryParentEquity + TemporaryNoncontrollingInterest
INSERT INTO checks
SELECT i.identity_key, i.severity, q.entity_id, q.accession_id, q.period_end,
       abs(q.temporary_equity - (q.temporary_parent_equity + q.temporary_nci)) > i.tol + 2 * q.round_unit
FROM equity_pivot q
JOIN identities i ON i.identity_key = 'eq_03_temporary_split'
WHERE q.temporary_equity IS NOT NULL AND q.temporary_parent_equity IS NOT NULL AND q.temporary_nci IS NOT NULL;

-- eq_04 — TotalLiabilitiesAndEquity = TotalLiabilities + TemporaryEquity + TotalEquity
INSERT INTO checks
SELECT i.identity_key, i.severity, q.entity_id, q.accession_id, q.period_end,
       abs(q.total_liab_and_equity - (q.total_liabilities + q.temporary_equity + q.total_equity)) > i.tol + 2 * q.round_unit
FROM equity_pivot q
JOIN identities i ON i.identity_key = 'eq_04_liab_temp_equity'
WHERE q.total_liab_and_equity IS NOT NULL AND q.total_liabilities IS NOT NULL
  AND q.temporary_equity IS NOT NULL AND q.total_equity IS NOT NULL;

-- is_01 — Revenue - CostOfRevenue = GrossProfit   (FASB ASC 220-10-45-1A), all three at one span
-- Also holds when a filed revenue line SMALLER than the total closes the gap (unless that line is the total less a filed
-- excise tax), when a filed line between cost of revenue and gross profit does (two of them: a charge and the depreciation
-- the cost of sales leaves out), or the company's own line.  Small gap: 1 % of revenue.
INSERT INTO candidates
WITH closed AS (
    SELECT p.pid
    FROM fact_pivot p JOIN bridge r ON r.pid = p.pid AND r.kind IN ('revenue_tag', 'sales_line')
    WHERE r.v < p.revenue
      AND abs(p.gross_profit - (r.v - p.cogs)) <= rounding([p.gross_profit, r.v, p.cogs])
      AND NOT EXISTS (SELECT 1 FROM bridge x
                      WHERE x.pid = p.pid AND x.kind = 'excise_line'
                        AND abs((p.revenue - r.v) - abs(x.v)) <= rounding([p.revenue, r.v, x.v]))
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN bridge l ON l.pid = p.pid AND l.kind = 'cost_line'
    WHERE coalesce(l.span = p.revenue_span, TRUE)
      AND abs(p.gross_profit - (p.revenue - p.cogs - abs(l.v))) <= rounding([p.gross_profit, p.revenue, p.cogs, l.v])
      AND NOT (l.is_excise AND EXISTS (
                SELECT 1 FROM bridge r
                WHERE r.pid = p.pid AND r.kind = 'revenue_tag'
                  AND abs((p.revenue - r.v) - abs(l.v)) <= rounding([p.revenue, r.v, l.v])))
    UNION
    SELECT p.pid
    FROM fact_pivot p
    JOIN bridge a ON a.pid = p.pid AND a.kind = 'cost_line' AND NOT a.is_excise
    JOIN bridge b ON b.pid = p.pid AND b.kind = 'cost_line' AND NOT b.is_excise AND abs(b.v) > abs(a.v)
    WHERE coalesce(a.span = p.revenue_span, TRUE) AND coalesce(b.span = p.revenue_span, TRUE)
      AND abs(p.gross_profit - (p.revenue - p.cogs - abs(a.v) - abs(b.v)))
              <= rounding([p.gross_profit, p.revenue, p.cogs, a.v, b.v])
)
SELECT i.identity_key, p.pid,
       CASE WHEN c.pid IS NULL THEN p.gross_profit - (p.revenue - p.cogs) ELSE 0 END,
       [p.gross_profit, p.revenue, p.cogs], 0.01 * abs(p.revenue), p.revenue_span
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_01_gross_profit'
LEFT JOIN closed c ON c.pid = p.pid
WHERE p.revenue IS NOT NULL AND p.cogs IS NOT NULL AND p.gross_profit IS NOT NULL
  AND NOT coalesce(p.revenue_span <> p.cogs_span OR p.revenue_span <> p.gross_profit_span, FALSE);

INSERT INTO terms
SELECT 'is_01_gross_profit', pid, v, span, FALSE FROM own_lines WHERE statement = 'income';

-- is_04 — PretaxIncome - IncomeTaxExpense = IncomeContinuingOps   (FASB ASC 740), every term at one span
-- PretaxIncome less tax is consolidated, IncomeContinuingOps is the parent's share.  The bridge also holds against the
-- consolidated figure, net income including NCI less discontinued operations, or the parent figure plus the filed
-- NetIncomeNCI; each with or without equity-method income; for a REIT (SIC 6798) with a filed gain on real estate shown
-- after tax; with the other lines read from the statement (`bridge:OtherLinesBelowPretax`); and with one or two filed or
-- company lines, or all the printed ones together.  A period known only from the exhibit 27 schedule is not tested where
-- the filing shows a minority or affiliates' line large enough to explain the gap.  Small gap: 2 % of the income from
-- continuing operations, or two printed units.
INSERT INTO candidates
WITH reported AS (
    SELECT pid, income_cont_ops AS v FROM fact_pivot
    UNION ALL
    SELECT pid, income_cont_ops_incl_nci FROM fact_pivot
    UNION ALL
    SELECT pid, net_income_incl_nci - coalesce(discontinued_ops_incl_nci, discontinued_ops, 0) FROM fact_pivot
    UNION ALL
    SELECT pid, income_cont_ops + net_income_nci FROM fact_pivot
),
add_back AS (
    SELECT pid, 0.0::DOUBLE AS v FROM fact_pivot
    UNION ALL
    SELECT pid, v FROM bridge WHERE kind = 'equity_method'
    UNION ALL
    SELECT b.pid, b.v FROM bridge b JOIN companies e ON TRUE
    JOIN fact_pivot p ON p.pid = b.pid AND p.entity_id = e.cik
    WHERE b.kind = 'property_gain' AND e.sic_code = '6798' AND coalesce(b.span = p.pretax_span, TRUE)
)
SELECT DISTINCT i.identity_key, p.pid,
       r.v - (p.pretax_income - p.tax_expense + a.v),
       [r.v, p.pretax_income, p.tax_expense, a.v],
       greatest(0.02 * abs(p.income_cont_ops),
                2 * list_min(list_filter([printed_unit(p.income_cont_ops), printed_unit(p.pretax_income),
                                          printed_unit(p.tax_expense)], lambda x: x > 0))),
       p.pretax_span
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_04_continuing_ops'
JOIN reported r ON r.pid = p.pid
JOIN add_back a ON a.pid = p.pid
WHERE p.pretax_income IS NOT NULL AND p.tax_expense IS NOT NULL AND p.income_cont_ops IS NOT NULL AND r.v IS NOT NULL
  AND NOT coalesce(p.pretax_span <> p.tax_span OR p.pretax_span <> p.cont_span, FALSE)
  AND NOT (coalesce(p.tax_bridge_from_schedule, FALSE) AND EXISTS (
        SELECT 1 FROM own_lines o JOIN fact_pivot x ON x.pid = o.pid
        WHERE x.entity_id = p.entity_id AND x.accession_id = p.accession_id AND x.pid <> p.pid AND o.statement = 'income'
          AND regexp_matches(lower(o.concept), 'minority|noncontrolling|affiliate')
          AND abs(o.v) >= abs(p.income_cont_ops - (p.pretax_income - p.tax_expense))));

INSERT INTO terms
SELECT 'is_04_continuing_ops', pid, v, span, TRUE FROM own_lines WHERE statement = 'income'
UNION ALL
SELECT 'is_04_continuing_ops', pid, sum(v), span, FALSE FROM own_lines
WHERE concept LIKE '%:line:is:%' GROUP BY pid, span HAVING count(*) >= 3
UNION ALL
SELECT 'is_04_continuing_ops', pid, v, span, TRUE FROM other_tags
WHERE unit = 'USD' AND (concept = 'bridge:OtherLinesBelowPretax'
   OR regexp_matches(concept, '^us-gaap:(MinorityInterestIn|IncomeLossFromEquityMethodInvestments|NetIncomeLossAttributableTo[A-Za-z]*Noncontrolling|PreferredStockDividendsIncomeStatementImpact|EquityMethodInvestment(OtherThanTemporaryImpairment|RealizedGainLossOnDisposal)|GainLoss[A-Za-z]*(RealEstate|Propert|EquityMethod))'));

-- is_10 — ComprehensiveIncome = NetIncome + OtherComprehensiveIncome, all three the parent's share and at one span
-- Also holds against NetIncomeToCommon (comprehensive income printed after the preferred dividends).  Where a parent figure
-- is the whole company's exact figure rounded, the exact one is read.
INSERT INTO checks
WITH exact AS (
    SELECT pid,
           unnest([comp_income, CASE WHEN abs(comp_income_incl_nci - comp_income) <= rounding([comp_income])
                                     THEN comp_income_incl_nci END]) AS comp
    FROM fact_pivot
),
income AS (
    SELECT pid, unnest([net_income, net_income_to_common,
                        CASE WHEN abs(net_income_incl_nci - net_income) <= rounding([net_income])
                             THEN net_income_incl_nci END]) AS v
    FROM fact_pivot
),
other AS (
    SELECT pid, unnest([oci, CASE WHEN abs(oci_incl_nci - oci) <= rounding([oci]) THEN oci_incl_nci END]) AS v
    FROM fact_pivot
),
closed AS (
    SELECT DISTINCT c.pid
    FROM exact c JOIN income n ON n.pid = c.pid JOIN other o ON o.pid = c.pid
    WHERE abs(c.comp - (n.v + o.v)) <= greatest(10000, rounding([c.comp, n.v, o.v]))
)
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, c.pid IS NULL
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_10_comprehensive_income'
LEFT JOIN closed c ON c.pid = p.pid
WHERE p.comp_income IS NOT NULL AND p.net_income IS NOT NULL AND p.oci IS NOT NULL
  AND NOT coalesce(p.comp_span <> p.net_income_span OR p.comp_span <> p.oci_span, FALSE);

-- is_11 — the same equation, all three consolidated (including noncontrolling interests)
-- The filed income of redeemable noncontrolling holders printed outside the total is a term.  Also holds where the statement
-- starts from the parent's net income and the filing shows it, and with the company's own line.
INSERT INTO candidates
SELECT i.identity_key, p.pid,
       CASE WHEN coalesce(
                     abs(p.comp_income_incl_nci - (p.net_income + p.oci_incl_nci))
                         <= rounding([p.comp_income_incl_nci, p.net_income, p.oci_incl_nci])
                 AND abs(p.comp_income_incl_nci - p.comp_income_nci - p.comp_income)
                         <= rounding([p.comp_income_incl_nci, p.comp_income_nci, p.comp_income])
                 AND abs(p.net_income_incl_nci - p.net_income - p.net_income_nci)
                         <= rounding([p.net_income_incl_nci, p.net_income, p.net_income_nci]), FALSE)
            THEN 0 ELSE p.comp_income_incl_nci - (p.net_income_incl_nci + p.oci_incl_nci) END,
       [p.comp_income_incl_nci, p.net_income_incl_nci, p.oci_incl_nci], 0, p.comp_incl_span
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_11_comprehensive_income_consolidated'
WHERE p.comp_income_incl_nci IS NOT NULL AND p.net_income_incl_nci IS NOT NULL AND p.oci_incl_nci IS NOT NULL
  AND NOT coalesce(p.comp_incl_span <> p.net_incl_span OR p.comp_incl_span <> p.oci_incl_span, FALSE);

INSERT INTO terms
SELECT 'is_11_comprehensive_income_consolidated', pid, v, span, FALSE FROM own_lines
WHERE statement IN ('comprehensive_income', 'income')
UNION ALL
SELECT 'is_11_comprehensive_income_consolidated', pid, v, span, FALSE FROM other_tags
WHERE unit = 'USD' AND regexp_matches(concept, '(Income|Loss)[A-Za-z]*AttributableToRedeemableNoncontrollingInterest');

-- is_12 — NetIncomeNCI carries the sign that makes the parent's and the whole company's income agree
-- Fails only when the three figures do not close as filed and do close with the opposite sign.
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       p.net_income_nci <> 0
       AND abs(p.net_income_incl_nci - (p.net_income + p.net_income_nci))
               > greatest(10000, rounding([p.net_income_incl_nci, p.net_income, p.net_income_nci]))
       AND abs(p.net_income_incl_nci - (p.net_income - p.net_income_nci))
               <= rounding([p.net_income_incl_nci, p.net_income, p.net_income_nci])
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_12_minority_share_sign'
WHERE p.net_income_incl_nci IS NOT NULL AND p.net_income IS NOT NULL AND p.net_income_nci IS NOT NULL
  AND NOT coalesce(p.net_incl_span <> p.net_income_span OR p.net_incl_span <> p.nci_span, FALSE);

-- is_13 — the same for comprehensive income
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       p.comp_income_nci <> 0
       AND abs(p.comp_income_incl_nci - (p.comp_income + p.comp_income_nci))
               > greatest(10000, rounding([p.comp_income_incl_nci, p.comp_income, p.comp_income_nci]))
       AND abs(p.comp_income_incl_nci - (p.comp_income - p.comp_income_nci))
               <= rounding([p.comp_income_incl_nci, p.comp_income, p.comp_income_nci])
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_13_minority_comprehensive_sign'
WHERE p.comp_income_incl_nci IS NOT NULL AND p.comp_income IS NOT NULL AND p.comp_income_nci IS NOT NULL
  AND NOT coalesce(p.comp_incl_span <> p.comp_span OR p.comp_incl_span <> p.comp_nci_span, FALSE);

-- eps_01 — NetIncomeToCommon = EPSBasic × WeightedAvgSharesBasic   (FASB ASC 260), every term at one span
-- Allowed: half a unit of the EPS per share (a cent, or a tenth of a cent where it shows one), half the count's unit times
-- the EPS, and half the dollar unit (the units of the EPS note where published).  The numerator may be the income to common;
-- that or the parent's net income less a filed allocation to participating securities; the net income itself where a filed
-- allocation separates it from the income to common to the dollar; the diluted computation's or the EPS note's numerator.
-- Participating shares filed apart come off the count; IFRS preference dividends off the profit; a reduction per share off
-- the income; the company's own allocation line may explain it.  A basic EPS printed as a continuing and a discontinued part
-- that add up to it carries one more half unit.  Small gap: 0.5 % of the income to common or one cent a share.
INSERT INTO candidates
WITH base AS (
    SELECT p.*, i.identity_key
    FROM fact_pivot p
    JOIN identities i ON i.identity_key = 'eps_01_basic_eps_consistency'
    WHERE p.eps_basic IS NOT NULL AND p.was_basic > 0 AND abs(p.net_income_to_common) > 1.0
      AND NOT coalesce(p.eps_basic_span <> p.was_basic_span OR p.eps_basic_span <> p.to_common_span, FALSE)
),
allocation AS (
    SELECT b.pid, abs(b.v) AS a FROM bridge b JOIN base p ON p.pid = b.pid
    WHERE b.kind = 'participating' AND b.v <> 0 AND coalesce(b.span = p.eps_basic_span, TRUE)
),
-- An allocation that is already out of the income to common, to the dollar, is not taken off twice.
deducted AS (
    SELECT DISTINCT p.pid FROM base p JOIN allocation a ON a.pid = p.pid
    WHERE p.net_income_span IS NOT DISTINCT FROM p.eps_basic_span
      AND abs(p.net_income - p.net_income_to_common) > 1
      AND abs(p.net_income - a.a - p.net_income_to_common) <= 1
),
numerators AS (
    SELECT pid, net_income_to_common AS v FROM base
    UNION ALL
    SELECT p.pid, p.net_income_to_common - s.s * a.a
    FROM base p JOIN allocation a ON a.pid = p.pid CROSS JOIN (VALUES (1), (-1)) s(s)
    WHERE (p.net_income_to_common < 0 OR s.s = 1) AND p.pid NOT IN (SELECT pid FROM deducted)
    UNION ALL
    SELECT p.pid, p.net_income - s.s * a.a
    FROM base p JOIN allocation a ON a.pid = p.pid CROSS JOIN (VALUES (1), (-1)) s(s)
    WHERE (p.net_income < 0 OR s.s = 1) AND p.net_income_span IS NOT DISTINCT FROM p.eps_basic_span
    UNION ALL
    SELECT pid, net_income FROM base WHERE pid IN (SELECT pid FROM deducted)
    UNION ALL
    SELECT b.pid, b.v FROM bridge b JOIN base p ON p.pid = b.pid
    WHERE b.kind IN ('net_income_diluted', 'note_numerator') AND coalesce(b.span = p.eps_basic_span, TRUE)
    UNION ALL
    SELECT p.pid, p.net_income_to_common - abs(b.v) FROM bridge b JOIN base p ON p.pid = b.pid
    WHERE b.kind = 'preference_dividends' AND coalesce(b.span = p.eps_basic_span, TRUE)
    UNION ALL
    SELECT p.pid, p.net_income_to_common - abs(b.v) * p.was_basic FROM bridge b JOIN base p ON p.pid = b.pid
    WHERE b.kind = 'eps_reduction' AND coalesce(b.span = p.eps_basic_span, TRUE)
    UNION ALL
    -- the basic count without the participating shares, with or without the income allocated to them
    SELECT p.pid, p.net_income_to_common - x.a + p.eps_basic * b.v
    FROM bridge b JOIN base p ON p.pid = b.pid
    JOIN (SELECT pid, a FROM allocation UNION ALL SELECT pid, 0 FROM base) x ON x.pid = p.pid
    WHERE b.kind = 'participating_shares' AND b.v > 0 AND b.v < p.was_basic AND coalesce(b.span = p.eps_basic_span, TRUE)
)
SELECT p.identity_key, p.pid, n.v - p.eps_basic * p.was_basic,
       NULL,      -- the allowance of this sum is in eps_allowed, below
       greatest(0.005 * abs(p.net_income_to_common), 0.01 * p.was_basic), p.eps_basic_span
FROM base p JOIN numerators n ON n.pid = p.pid
WHERE n.v IS NOT NULL;

-- The allowance of the EPS sum is not the half-units of a list of figures, so it is kept apart.
CREATE OR REPLACE TEMP TABLE eps_allowed AS
SELECT p.pid,
       (0.5 * power(10, -greatest(2, least(4, CASE
             WHEN round(abs(p.eps_basic), 2) = round(abs(p.eps_basic), 4) THEN 2
             WHEN round(abs(p.eps_basic), 3) = round(abs(p.eps_basic), 4) THEN 3 ELSE 4 END))))
       * p.was_basic AS half_eps_times_shares,
       abs(p.eps_basic) * coalesce((SELECT max(0.5 * b.v) FROM bridge b WHERE b.pid = p.pid AND b.kind = 'note_share_unit'),
                                   0.5 * printed_unit(p.was_basic))
       + coalesce((SELECT max(0.5 * b.v) FROM bridge b WHERE b.pid = p.pid AND b.kind = 'note_income_unit'),
                  0.5 * printed_unit(p.net_income_to_common)) + 0.01 AS rest,
       EXISTS (SELECT 1 FROM bridge c JOIN bridge d ON d.pid = c.pid AND d.kind = 'eps_discontinued'
               WHERE c.pid = p.pid AND c.kind = 'eps_continuing' AND abs(c.v + d.v - p.eps_basic) < 1e-9) AS two_parts
FROM fact_pivot p
WHERE p.eps_basic IS NOT NULL AND p.was_basic > 0;

INSERT INTO terms
SELECT 'eps_01_basic_eps_consistency', pid, v, span, FALSE FROM own_lines
WHERE statement = 'income' AND regexp_matches(lower(concept), 'participat|unvested|two-?class|allocat');

-- eps_03 — WeightedAvgSharesDiluted >= WeightedAvgSharesBasic   (FASB ASC 260-10-45), both of the same span
-- A basic count to the share beside a diluted one in thousands is compared in thousands.
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       p.was_basic > p.was_diluted
       AND NOT (p.was_diluted % 1000 = 0 AND p.was_basic % 1000 <> 0
                AND p.was_basic - p.was_diluted <= rounding([p.was_diluted]))
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'eps_03_diluted_shares_ge_basic'
WHERE p.was_basic IS NOT NULL AND p.was_diluted IS NOT NULL
  AND NOT coalesce(p.was_basic_span <> p.was_diluted_span, FALSE);

-- eps_04 — the average and the outstanding share count are on one scale: their ratio is not a thousand or a million
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       greatest(p.shares_outstanding / p.was_basic, p.was_basic / p.shares_outstanding) BETWEEN 900 AND 1100
       OR greatest(p.shares_outstanding / p.was_basic, p.was_basic / p.shares_outstanding) BETWEEN 900000 AND 1100000
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'eps_04_share_count_scale'
WHERE p.was_basic > 0 AND p.shares_outstanding > 0;

-- cf_01 — NetChangeInCash = operating + investing + financing + exchange rates + discontinued + other, at one span
-- A missing exchange-rate, discontinued or other line counts as 0.  A filed or company line of the discontinued operations'
-- cash or the exchange effect may close the sum.  Small gap: 1 % of the change in cash, or three printed units.
INSERT INTO candidates
WITH x AS (
    SELECT p.*,
           CASE WHEN coalesce(p.fx_span = p.cash_span, TRUE) THEN p.fx_effect END           AS fx,
           CASE WHEN coalesce(p.cfd_span = p.cash_span, TRUE) THEN p.cf_discontinued END    AS disc,
           CASE WHEN coalesce(p.cfx_span = p.cash_span, TRUE) THEN p.cf_other END           AS other
    FROM fact_pivot p
)
SELECT i.identity_key, x.pid,
       x.net_change_cash - (x.cfo + x.cfi + x.cff + coalesce(x.fx, 0) + coalesce(x.disc, 0) + coalesce(x.other, 0)),
       [x.net_change_cash, x.cfo, x.cfi, x.cff, x.fx, x.disc, x.other],
       greatest(0.01 * abs(x.net_change_cash),
                3 * list_min(list_filter(list_transform([x.net_change_cash, x.cfo, x.cfi, x.cff],
                                                        lambda v: printed_unit(v)), lambda u: u > 0))),
       x.cash_span
FROM x
JOIN identities i ON i.identity_key = 'cf_01_big_five'
WHERE x.net_change_cash IS NOT NULL AND x.cfo IS NOT NULL AND x.cfi IS NOT NULL AND x.cff IS NOT NULL
  AND NOT coalesce(x.cash_span <> x.cfo_span OR x.cash_span <> x.cfi_span OR x.cash_span <> x.cff_span, FALSE);

INSERT INTO terms
SELECT 'cf_01_big_five', pid, v, span, FALSE FROM own_lines WHERE statement = 'cash_flow'
UNION ALL
SELECT 'cf_01_big_five', pid, v, span, FALSE FROM other_tags
WHERE unit = 'USD' AND regexp_matches(concept, '^us-gaap:(EffectOfExchangeRateOnCash|NetCashProvidedByUsedInDiscontinuedOperations|CashProvidedByUsedIn[A-Za-z]*DiscontinuedOperations|EffectOfExchangeRate[A-Za-z]*DiscontinuedOperations)');

-- ps_03 — the fiscal-period label is one of Q1-Q4, FY, TTM, H1, H2, M9, or T1 / T3 on a transition report (10-QT, 10-KT).
-- The universe holds annual reports only, so T1 and T3 fail here.
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       p.fp NOT IN ('Q1', 'Q2', 'Q3', 'Q4', 'FY', 'TTM', 'H1', 'H2', 'M9')
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'ps_03_fiscal_period_valid'
WHERE p.fp <> '';

-- The verdict on the sums a filed line may explain.  A period fails when no reading of the sum closes within its rounding,
-- the gap is over 10,000 (not for the EPS sum) and over the small-gap size, and no term (or, where allowed, no two terms
-- together) makes up the gap.
INSERT INTO checks
WITH read AS (
    SELECT c.identity_key, c.pid, c.gap, c.small, c.span,
           CASE WHEN c.identity_key = 'eps_01_basic_eps_consistency'
                THEN e.half_eps_times_shares * (CASE WHEN e.two_parts THEN 2 ELSE 1 END) + e.rest
                ELSE rounding(c.figures) END AS allowed,
           CASE WHEN c.identity_key = 'eps_01_basic_eps_consistency' THEN 0 ELSE 10000 END AS floor_value,
           e.half_eps_times_shares
    FROM candidates c
    LEFT JOIN eps_allowed e ON e.pid = c.pid AND c.identity_key = 'eps_01_basic_eps_consistency'
),
period AS (
    SELECT identity_key, pid,
           bool_or(abs(gap) <= allowed OR abs(gap) <= floor_value
                   OR coalesce(abs(gap) <= half_eps_times_shares, FALSE)) AS closes,
           min(abs(gap)) <= max(small) AS is_small
    FROM read GROUP BY identity_key, pid
),
open_sums AS (
    SELECT r.* FROM read r
    JOIN period p ON p.identity_key = r.identity_key AND p.pid = r.pid
    WHERE NOT p.closes AND NOT coalesce(p.is_small, FALSE)
),
lines AS (
    SELECT DISTINCT t.identity_key, t.pid, abs(t.v) AS v, t.span, t.pairs
    FROM terms t WHERE t.v <> 0 AND (t.identity_key, t.pid) IN (SELECT identity_key, pid FROM open_sums)
),
explained AS (
    SELECT o.identity_key, o.pid
    FROM open_sums o JOIN lines a ON a.identity_key = o.identity_key AND a.pid = o.pid
    WHERE coalesce(a.span = o.span, TRUE) AND abs(abs(o.gap) - a.v) <= o.allowed + rounding([a.v])
    UNION
    SELECT o.identity_key, o.pid
    FROM open_sums o
    JOIN lines a ON a.identity_key = o.identity_key AND a.pid = o.pid AND a.pairs
    JOIN lines b ON b.identity_key = a.identity_key AND b.pid = a.pid AND b.pairs AND b.v > a.v
    WHERE coalesce(a.span = o.span, TRUE) AND coalesce(b.span = o.span, TRUE)
      AND least(abs(abs(o.gap) - (a.v + b.v)), abs(abs(o.gap) - (b.v - a.v))) <= o.allowed + rounding([a.v, b.v])
)
SELECT i.identity_key, i.severity, f.entity_id, f.accession_id, f.period_end,
       NOT p.closes AND NOT coalesce(p.is_small, FALSE) AND x.pid IS NULL
FROM period p
JOIN identities i ON i.identity_key = p.identity_key
JOIN fact_pivot f ON f.pid = p.pid
LEFT JOIN (SELECT DISTINCT identity_key, pid FROM explained) x ON x.identity_key = p.identity_key AND x.pid = p.pid;

-- sp_01 — TotalAssets > 0.  An empty shell (assets and total liabilities and equity both exactly 0, no positive asset
-- line, liabilities that close against the equity) is an empty balance sheet, not a failure.
INSERT INTO checks
WITH s AS (
    SELECT p.*,
           coalesce(p.total_liabilities,
                    CASE WHEN p.current_liabilities IS NOT NULL OR p.noncurrent_liabilities IS NOT NULL
                         THEN coalesce(p.current_liabilities, 0) + coalesce(p.noncurrent_liabilities, 0) END) AS liab
    FROM fact_pivot p
    WHERE p.total_assets IS NOT NULL
)
SELECT i.identity_key, i.severity, s.entity_id, s.accession_id, s.period_end,
       coalesce(s.total_assets <= 0
           AND (s.total_assets <> 0 OR s.total_liab_and_equity IS DISTINCT FROM 0
                OR coalesce(s.cash > 0, FALSE) OR coalesce(s.inventory > 0, FALSE)
                OR coalesce(s.current_assets > 0, FALSE) OR coalesce(s.noncurrent_assets > 0, FALSE)
                OR coalesce(s.ppe_net > 0, FALSE)
                OR (s.liab IS NOT NULL
                    AND (s.total_equity IS NOT NULL OR s.parent_equity IS NOT NULL)
                    AND NOT coalesce(abs(s.liab + s.total_equity + coalesce(s.temp_equity, 0))
                                     <= rounding([s.liab, s.total_equity, s.temp_equity]), FALSE)
                    AND NOT coalesce(abs(s.liab + s.parent_equity + coalesce(s.temp_equity, 0))
                                     <= rounding([s.liab, s.parent_equity, s.temp_equity]), FALSE))), FALSE)
FROM s
JOIN identities i ON i.identity_key = 'sp_01_total_assets_positive';

-- sp_03 — CashAndEquivalents >= 0
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, p.cash < 0
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'sp_03_cash_nonnegative'
WHERE p.cash IS NOT NULL;

-- sp_06 — TotalDebt >= 0
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, p.total_debt < 0
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'sp_06_total_debt_nonnegative'
WHERE p.total_debt IS NOT NULL;

-- sp_07 — Inventory >= 0
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, p.inventory < 0
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'sp_07_inventory_nonnegative'
WHERE p.inventory IS NOT NULL;

-- sp_08 — GrossProfit <= TotalRevenue
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, p.gross_profit > p.revenue
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'sp_08_gross_profit_le_revenue'
WHERE p.revenue IS NOT NULL AND p.gross_profit IS NOT NULL;

-- sp_09 — CostOfRevenue >= 0
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, p.cogs < 0
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'sp_09_cogs_nonnegative'
WHERE p.cogs IS NOT NULL;

-- sp_11 — in a fiscal year with a positive operating income, TotalRevenue is at least that operating income and at least
-- the cost of revenue.  Banks and lenders (SIC 6000-6199) are out of scope.  A filing whose one goods, services or lease
-- line clears the floor passes: that line is published as its TotalRevenue.
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               (r.income_min - p.revenue_max > i.tol * r.income_min
                OR (coalesce(r.cost_min, 0) > 0 AND r.cost_min - p.revenue_max > i.tol * r.cost_min))
           AND r.floor_value - p.revenue_max > 10000
           AND NOT coalesce(r.revenue_max < r.floor_value
                            AND r.goods_filed <> r.services_filed
                            AND r.sales_line_min >= r.floor_value
                            AND coalesce(nullif(p.goods_line, 0), nullif(p.services_line, 0)) IS NOT NULL, FALSE)
           AND NOT coalesce(r.revenue_max < r.floor_value
                            AND NOT r.goods_filed AND NOT r.services_filed
                            AND r.lease_filed <> r.lease_old_filed
                            AND r.lease_line_min >= r.floor_value
                            AND coalesce(nullif(p.lease_line, 0), nullif(p.lease_line_old, 0)) IS NOT NULL, FALSE), FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'sp_11_revenue_floor'
JOIN revenue_floor r ON r.entity_id = p.entity_id AND r.period_end = p.period_end
LEFT JOIN companies e ON e.cik = p.entity_id
WHERE p.fp = 'FY'
  AND (p.period_span_days IS NULL OR p.period_span_days BETWEEN 300 AND 400)
  AND p.revenue_max IS NOT NULL
  AND r.income_min > 0
  AND NOT coalesce(try_cast(e.sic_code AS INTEGER) BETWEEN 6000 AND 6199, FALSE);

-- ============================================================================
-- Violations — the failed checks.  A filing that a later amendment replaced is
-- not held against the dataset, as in the published measurement.
-- ============================================================================

CREATE OR REPLACE TEMP VIEW violations AS
SELECT c.identity_key, c.severity, c.entity_id, c.accession_id, c.period_end
FROM checks c
JOIN universe u ON u.accession_id = c.accession_id
WHERE c.failed AND u.superseded_by IS NULL;

-- ============================================================================
-- Filing-level status — evaluable (at least one standardized numeric fact) and
-- has_error (fails at least one identity).  Every result below reads this.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE filings_with_status AS
SELECT
    u.accession_id, u.entity_id, u.report_date, u.accepted_at,
    u.accession_id IN (SELECT accession_id FROM violations WHERE severity = 'error') AS has_error
FROM universe u
WHERE u.accession_id IN (
    SELECT accession_id FROM facts
    WHERE in_universe AND standard_concept IS NOT NULL AND standard_concept <> 'Other' AND v IS NOT NULL
);

-- ============================================================================
-- §RESULT 1 — Headline accuracy.  The single number to quote.
-- ============================================================================

.print ''
.print '======================================================================='
.print '  RESULT 1: HEADLINE ACCURACY (S&P 500 FY filings passing every error)'
.print '======================================================================='

SELECT
    (SELECT count(*) FROM universe)                       AS filings_in_universe,
    count(*)                                              AS evaluable_filings,
    count(*) FILTER (WHERE has_error)                     AS filings_with_errors,
    count(*) FILTER (WHERE NOT has_error)                 AS clean_filings,
    round(100.0 * count(*) FILTER (WHERE NOT has_error)::DOUBLE / count(*), 2)
                                                          AS accuracy_pct
FROM filings_with_status;

-- ============================================================================
-- §RESULT 2 — Per-identity table: how many filings each identity could be
-- tested on, how many failed.  An identity with 0 filings tested proves nothing.
-- ============================================================================

.print ''
.print '======================================================================='
.print '  RESULT 2: PER-IDENTITY PASS RATE (most failures first)'
.print '======================================================================='

SELECT
    i.identity_key,
    i.tol                                    AS tolerance,
    count(DISTINCT c.accession_id)           AS filings_tested,
    count(DISTINCT v.accession_id)           AS filings_failed,
    round(100.0 - 100.0 * count(DISTINCT v.accession_id)::DOUBLE
                  / nullif(count(DISTINCT c.accession_id), 0), 3) AS pass_rate_pct
FROM identities i
LEFT JOIN checks c     ON c.identity_key = i.identity_key
LEFT JOIN violations v ON v.identity_key = c.identity_key AND v.accession_id = c.accession_id
GROUP BY i.identity_key, i.tol
ORDER BY filings_failed DESC, i.identity_key;

-- ============================================================================
-- §RESULT 3 — 80/20 Pareto.  Which identities account for 80 % of failures.
-- ============================================================================

.print ''
.print '======================================================================='
.print '  RESULT 3: PARETO — top identities causing 80% of violations'
.print '======================================================================='

WITH per_id AS (
    SELECT identity_key, count(*) AS n
    FROM violations WHERE severity = 'error'
    GROUP BY identity_key
),
totals AS (SELECT sum(n)::DOUBLE AS s FROM per_id),
ranked AS (
    SELECT identity_key, n,
           round(100.0 * n / NULLIF((SELECT s FROM totals), 0), 2) AS pct,
           round(100.0 * sum(n) OVER (ORDER BY n DESC, identity_key)
                 / NULLIF((SELECT s FROM totals), 0), 2)            AS cumulative_pct
    FROM per_id
)
SELECT * FROM ranked
WHERE cumulative_pct <= 80
   OR cumulative_pct = (SELECT min(cumulative_pct) FROM ranked WHERE cumulative_pct > 80)
ORDER BY n DESC;

-- ============================================================================
-- §RESULT 4 — Top 20 violating entities.  Audit targets.
-- ============================================================================

.print ''
.print '======================================================================='
.print '  RESULT 4: TOP 20 VIOLATING S&P 500 ENTITIES'
.print '======================================================================='

SELECT
    e.cik,
    e.name,
    e.sector,
    count(DISTINCT v.accession_id)        AS filings_with_violations,
    count(*)                              AS total_violations,
    count(DISTINCT v.identity_key)        AS distinct_identities_failed
FROM companies e
JOIN violations v ON v.entity_id = e.cik AND v.severity = 'error'
JOIN filings_with_status f ON f.accession_id = v.accession_id
GROUP BY e.cik, e.name, e.sector
ORDER BY total_violations DESC, distinct_identities_failed DESC, e.cik
LIMIT 20;

-- ============================================================================
-- §RESULT 5 — Accuracy by sector (modern era, ≥ 2010).  XBRL was only
-- mandatory for large filers from 2009/2010 onward; the pre-2010 universe
-- is sparse and shouldn't drive the headline.
-- ============================================================================

.print ''
.print '======================================================================='
.print '  RESULT 5: ACCURACY BY SECTOR (modern era only, report_date >= 2010)'
.print '======================================================================='

SELECT
    coalesce(e.sector, '(unknown)') AS sector,
    count(*)                                   AS filings,
    count(*) FILTER (WHERE f.has_error)        AS with_errors,
    round(100.0 * count(*) FILTER (WHERE NOT f.has_error)::DOUBLE / count(*), 2)
                                               AS accuracy_pct
FROM filings_with_status f
JOIN companies e ON e.cik = f.entity_id
WHERE f.report_date >= '2010-01-01'
GROUP BY e.sector
ORDER BY filings DESC;

-- ============================================================================
-- §RESULT 6 — Accuracy by era.  XBRL was optional before 2010, so the honest
-- number is the modern-era line.
-- ============================================================================

.print ''
.print '======================================================================='
.print '  RESULT 6: ACCURACY BY ERA'
.print '======================================================================='

SELECT
    CASE WHEN report_date >= '2010-01-01'
         THEN 'modern (>=2010)' ELSE 'legacy (<2010)' END AS era,
    count(*)                                   AS filings,
    count(*) FILTER (WHERE has_error)          AS with_errors,
    round(100.0 * count(*) FILTER (WHERE NOT has_error)::DOUBLE / count(*), 2)
                                               AS accuracy_pct
FROM filings_with_status
GROUP BY era ORDER BY era;

-- ============================================================================
-- §RESULT 7 — Concept-coverage gaps.  Standard concepts that are present
-- on < 50 % of S&P 500 FY filings — either niche / sector-specific or a
-- coverage-improvement opportunity.
-- ============================================================================

.print ''
.print '======================================================================='
.print '  RESULT 7: STANDARD CONCEPTS WITH LOW COVERAGE (<50% of S&P 500 filings)'
.print '======================================================================='

WITH covered AS (
    SELECT standard_concept,
           count(DISTINCT accession_id) AS filings_carrying
    FROM facts
    WHERE in_universe
    GROUP BY standard_concept
),
total AS (SELECT count(*)::DOUBLE AS n FROM universe)
SELECT
    standard_concept,
    filings_carrying,
    round(100.0 * filings_carrying / NULLIF((SELECT n FROM total), 0), 2) AS coverage_pct
FROM covered
WHERE standard_concept <> 'Other'
  AND filings_carrying < 0.5 * (SELECT n FROM total)
ORDER BY coverage_pct ASC, standard_concept
LIMIT 30;

.print ''
.print '======================================================================='
.print '  end of accuracy_check.sql.  Sources: docs/accuracy/methodology.md'
.print '                                       docs/accuracy/identities.json'
.print '======================================================================='
