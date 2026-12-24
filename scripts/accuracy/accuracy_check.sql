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
-- window of the current data, and this script reads the published rows.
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
-- 'absolute': no slack beyond the rounding of the filing itself.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE identities AS
SELECT * FROM (VALUES
    ('bs_01_accounting_equation',               'percent',  0.005, 'error'),
    ('bs_02_assets_partition',                  'percent',  0.01,  'error'),
    ('bs_03_liabilities_partition',             'percent',  0.01,  'error'),
    ('bs_04_liab_and_equity_eq_assets',         'percent',  0.005, 'error'),
    ('bs_07_ppe_net',                           'percent',  0.01,  'error'),
    ('eq_01_total_parent_nci',                  'absolute', 0.0,   'error'),
    ('eq_02_parent_common_preferred',           'absolute', 0.0,   'error'),
    ('eq_03_temporary_split',                   'absolute', 0.0,   'error'),
    ('eq_04_liab_temp_equity',                  'absolute', 0.0,   'error'),
    ('is_01_gross_profit',                      'percent',  0.01,  'error'),
    ('is_04_continuing_ops',                    'percent',  0.02,  'error'),
    ('is_10_comprehensive_income',              'percent',  0.01,  'error'),
    ('is_11_comprehensive_income_consolidated', 'percent',  0.01,  'error'),
    ('eps_01_basic_eps_consistency',            'percent',  0.005, 'error'),
    ('eps_03_diluted_shares_ge_basic',          'absolute', 0.0,   'error'),
    ('ps_03_fiscal_period_valid',               'absolute', 0.0,   'error'),
    ('sp_01_total_assets_positive',             'absolute', 0.0,   'error'),
    ('sp_03_cash_nonnegative',                  'absolute', 0.0,   'error'),
    ('sp_06_total_debt_nonnegative',            'absolute', 0.0,   'error'),
    ('sp_07_inventory_nonnegative',             'absolute', 0.0,   'error'),
    ('sp_08_gross_profit_le_revenue',           'absolute', 0.0,   'error'),
    ('sp_09_cogs_nonnegative',                  'absolute', 0.0,   'error'),
    ('sp_11_revenue_floor',                     'percent',  0.01,  'error')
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
            ORDER BY f.accepted_at DESC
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
-- It reads the rows chosen for a line.  A row without a standard name whose tag
-- or data_quality says that it stands for no line is left out: it sets no
-- rounding unit and closes no gap.
--
-- `span` puts a year (300-400 days) in class 0 and a quarter (75-105 days) in
-- class 1; any other length is its own day count.  Two income-statement lines
-- are compared only at the same span.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE facts AS
SELECT
    f.entity_id, f.accession_id, f.period_end,
    coalesce(f.fiscal_period, '')  AS fp,
    f.concept, f.standard_concept, f.priority, f.unit, f.numeric_value AS v,
    f.period_start IS NULL         AS is_instant,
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
                                 'us-gaap:OperatingLeasesIncomeStatementLeaseRevenue'))))
  AND (f.standard_concept <> 'Other'
       OR (f.concept NOT LIKE 'ext:%' AND f.concept NOT LIKE '%:line:%' AND f.concept NOT LIKE '%@%'
           AND coalesce(f.data_quality, '') NOT IN ('ex27_other_line', 'ex27_wrong', 'filed_other_line', 'filed_wrong')));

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
WHERE f.in_universe
GROUP BY f.entity_id, f.accession_id, f.period_end, f.fp;

-- ============================================================================
-- Bridge lines — other lines the SAME filing reports for the SAME period that
-- the descriptions in identities.json name as a legitimate part of an equation
-- (redeemable equity, equity-method income, an excise-tax line, ...).  A bridge
-- can only clear a filing, and only with a filed amount.
-- ============================================================================

CREATE OR REPLACE TEMP TABLE bridge AS
WITH tagged AS (
    SELECT f.accession_id, f.period_end, f.fp, f.v, f.span,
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
                         'us-gaap:UndistributedContinuingOperationEarningsLossAllocationToParticipatingSecuritiesBasic')
                    THEN 'participating' END,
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
JOIN fact_pivot p ON p.accession_id = t.accession_id AND p.period_end = t.period_end AND p.fp = t.fp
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
    MAX(CASE WHEN f.priority = 1 AND f.standard_concept = 'TotalLiabilitiesAndEquity'       THEN f.v END) AS total_liab_and_equity
FROM facts f
WHERE f.in_universe AND f.is_instant AND f.v IS NOT NULL AND regexp_matches(f.unit, '^[A-Z]{3}$')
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
-- Checks — one row per (identity, filing, period) that has every input the
-- identity needs, with failed = TRUE / FALSE.  A filing without the inputs is
-- not tested on that identity; RESULT 2 shows how many filings were.
--
-- Three rules apply to the percent identities, exactly as in the published
-- measurement:
--   • the gap must exceed the tolerance;
--   • a gap above an UPPER BOUND is not counted as an error.  A gap that large
--     means the filer presents the statement in a way the simple equation does
--     not describe (a separate-account asset, a divested segment, several share
--     classes).  The bound is written next to each identity: 10% for bs_01 and
--     bs_04, 5% for bs_02, bs_03 and eps_01, 20% for bs_07, is_04, is_10 and
--     is_11.  is_01 has none;
--   • a gap of 10,000 or less in currency units is rounding (not eps_01).
-- ============================================================================

CREATE OR REPLACE TEMP TABLE checks (
    identity_key VARCHAR, severity VARCHAR, entity_id VARCHAR, accession_id VARCHAR, period_end DATE, failed BOOLEAN
);

-- bs_01 — Assets = Liabilities + Equity (+ temporary equity)   (FASB ASC 210-10; Penman §8.1)
INSERT INTO checks
WITH m AS (
    SELECT pid, v FROM bridge WHERE kind = 'mezzanine'
    UNION ALL
    SELECT pid, sum(v) FROM (SELECT DISTINCT pid, v FROM bridge WHERE kind = 'mezzanine') GROUP BY pid
),
closed AS (
    SELECT DISTINCT p.pid
    FROM fact_pivot p JOIN m ON m.pid = p.pid JOIN identities i ON i.identity_key = 'bs_01_accounting_equation'
    WHERE abs(p.total_assets - (p.total_liabilities + p.total_equity + m.v)) / nullif(abs(p.total_assets), 0) <= i.tol
)
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.total_assets - (p.total_liabilities + p.total_equity)) / nullif(abs(p.total_assets), 0) > i.tol
           AND abs(p.total_assets - (p.total_liabilities + p.total_equity + coalesce(p.temp_equity, 0)))
                   / nullif(abs(p.total_assets), 0) > i.tol
           AND abs(p.total_assets - (p.total_liabilities + p.total_equity)) / nullif(abs(p.total_assets), 0) <= 0.10
           AND abs(p.total_assets - (p.total_liabilities + p.total_equity + coalesce(p.temp_equity, 0))) > 10000
           AND c.pid IS NULL, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_01_accounting_equation'
LEFT JOIN closed c ON c.pid = p.pid
WHERE p.total_assets IS NOT NULL AND p.total_liabilities IS NOT NULL AND p.total_equity IS NOT NULL;

-- bs_02 — CurrentAssets + NoncurrentAssets = TotalAssets   (FASB ASC 210-10-45)
-- Not failed when the noncurrent line is under 10% of the total: the filer tagged one sub-line as the subtotal.
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               p.noncurrent_assets >= 0.10 * abs(p.total_assets)
           AND abs(p.total_assets - (p.current_assets + p.noncurrent_assets)) / nullif(abs(p.total_assets), 0) > i.tol
           AND abs(p.total_assets - (p.current_assets + p.noncurrent_assets)) / nullif(abs(p.total_assets), 0) <= 0.05
           AND abs(p.total_assets - (p.current_assets + p.noncurrent_assets)) > 10000, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_02_assets_partition'
WHERE p.total_assets IS NOT NULL AND p.current_assets IS NOT NULL AND p.noncurrent_assets IS NOT NULL;

-- bs_03 — CurrentLiabilities + NoncurrentLiabilities = TotalLiabilities   (same 10% rule as bs_02)
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               p.noncurrent_liabilities >= 0.10 * abs(p.total_liabilities)
           AND abs(p.total_liabilities - (p.current_liabilities + p.noncurrent_liabilities))
                   / nullif(abs(p.total_liabilities), 0) > i.tol
           AND abs(p.total_liabilities - (p.current_liabilities + p.noncurrent_liabilities))
                   / nullif(abs(p.total_liabilities), 0) <= 0.05
           AND abs(p.total_liabilities - (p.current_liabilities + p.noncurrent_liabilities)) > 10000, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_03_liabilities_partition'
WHERE p.total_liabilities IS NOT NULL AND p.current_liabilities IS NOT NULL AND p.noncurrent_liabilities IS NOT NULL;

-- bs_04 — the filed "Total liabilities and equity" line = TotalAssets
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.total_liab_and_equity - p.total_assets) / nullif(abs(p.total_assets), 0) > i.tol
           AND abs(p.total_liab_and_equity - p.total_assets) / nullif(abs(p.total_assets), 0) <= 0.10
           AND abs(p.total_liab_and_equity - p.total_assets) > 10000, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_04_liab_and_equity_eq_assets'
WHERE p.total_assets IS NOT NULL AND p.total_liab_and_equity IS NOT NULL;

-- bs_07 — PPENet = PPEGross - AccumulatedDepreciation
-- Also holds when filed land, construction in progress, other net property or finance-lease assets (any combination),
-- a second accumulated-depreciation line, or a held-for-sale property line closes the gap within 0.1% of gross.
INSERT INTO checks
WITH pick AS (
    SELECT a.x AS land, b.x AS cip, c.x AS other_net, d.x AS fin_lease
    FROM (VALUES (0), (1)) a(x), (VALUES (0), (1)) b(x), (VALUES (0), (1)) c(x), (VALUES (0), (1)) d(x)
),
closed AS (
    SELECT p.pid
    FROM fact_pivot p CROSS JOIN pick k
    WHERE abs(p.ppe_net - (p.ppe_gross - abs(p.accum_dep) + k.land * coalesce(p.ppe_land, 0)
                           + k.cip * coalesce(p.ppe_cip, 0) + k.other_net * coalesce(p.ppe_other_net, 0)
                           + k.fin_lease * coalesce(p.ppe_fin_lease, 0))) <= 0.001 * abs(p.ppe_gross)
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN bridge b ON b.pid = p.pid AND b.kind = 'ppe_contra'
    WHERE abs(p.ppe_net - (p.ppe_gross - abs(p.accum_dep) - abs(b.v))) <= 0.001 * abs(p.ppe_gross)
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN bridge b ON b.pid = p.pid AND b.kind = 'ppe_held_for_sale'
    WHERE abs(abs(p.ppe_net - (p.ppe_gross - abs(p.accum_dep))) - abs(b.v)) <= 0.001 * abs(p.ppe_gross)
)
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.ppe_net - (p.ppe_gross - abs(p.accum_dep))) / nullif(abs(p.ppe_gross), 0) > i.tol
           AND abs(p.ppe_net - (p.ppe_gross - abs(p.accum_dep) + coalesce(p.ppe_land, 0) + coalesce(p.ppe_cip, 0)))
                   / nullif(abs(p.ppe_gross), 0) > i.tol
           AND abs(p.ppe_net - (p.ppe_gross - abs(p.accum_dep))) / nullif(abs(p.ppe_gross), 0) <= 0.20
           AND abs(p.ppe_net - (p.ppe_gross - abs(p.accum_dep))) > 10000
           AND c.pid IS NULL, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'bs_07_ppe_net'
LEFT JOIN closed c ON c.pid = p.pid
WHERE p.ppe_net IS NOT NULL AND p.ppe_gross IS NOT NULL AND p.accum_dep IS NOT NULL;

-- eq_01 — TotalEquity = ParentEquity + NoncontrollingInterest   (slack: 2 rounding units of the filing)
INSERT INTO checks
SELECT i.identity_key, i.severity, q.entity_id, q.accession_id, q.period_end,
       abs(q.total_equity - (q.parent_equity + q.noncontrolling_interest)) > i.tol + 2 * q.round_unit
FROM equity_pivot q
JOIN identities i ON i.identity_key = 'eq_01_total_parent_nci'
WHERE q.total_equity IS NOT NULL AND q.parent_equity IS NOT NULL AND q.noncontrolling_interest IS NOT NULL;

-- eq_02 — ParentEquity = CommonEquity + PreferredEquity   (not tested when only the par value of the preferred is known)
INSERT INTO checks
SELECT i.identity_key, i.severity, q.entity_id, q.accession_id, q.period_end,
       abs(q.parent_equity - (q.common_equity + q.preferred_equity)) > i.tol + 2 * q.round_unit
FROM equity_pivot q
JOIN identities i ON i.identity_key = 'eq_02_parent_common_preferred'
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

-- is_01 — Revenue - CostOfRevenue = GrossProfit   (FASB ASC 220-10-45-1A)
-- Also holds when another filed revenue line, or a filed line shown between cost of revenue and gross profit, closes the
-- gap within 0.1%.  A revenue line that differs from the elected one by a filed excise tax does not count.
INSERT INTO checks
WITH closed AS (
    SELECT p.pid
    FROM fact_pivot p JOIN bridge r ON r.pid = p.pid AND r.kind IN ('revenue_tag', 'sales_line')
    WHERE r.v <> p.revenue
      AND abs(p.gross_profit - (r.v - p.cogs)) <= 0.001 * abs(r.v)
      AND NOT EXISTS (SELECT 1 FROM bridge x
                      WHERE x.pid = p.pid AND x.kind = 'excise_line'
                        AND abs((p.revenue - r.v) - abs(x.v)) <= 0.001 * abs(p.revenue))
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN bridge l ON l.pid = p.pid AND l.kind = 'cost_line'
    WHERE l.span = p.revenue_span
      AND abs(p.gross_profit - (p.revenue - p.cogs - abs(l.v))) <= 0.001 * abs(p.revenue)
      AND NOT (l.is_excise AND EXISTS (
                SELECT 1 FROM bridge r
                WHERE r.pid = p.pid AND r.kind = 'revenue_tag'
                  AND abs((p.revenue - r.v) - abs(l.v)) <= 0.001 * abs(p.revenue)))
)
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.gross_profit - (p.revenue - p.cogs)) / nullif(abs(p.revenue), 0) > i.tol
           AND abs(p.gross_profit - (p.revenue - p.cogs)) > 10000
           AND NOT coalesce(p.revenue_span <> p.cogs_span OR p.revenue_span <> p.gross_profit_span, FALSE)
           AND c.pid IS NULL, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_01_gross_profit'
LEFT JOIN closed c ON c.pid = p.pid
WHERE p.revenue IS NOT NULL AND p.cogs IS NOT NULL AND p.gross_profit IS NOT NULL;

-- is_04 — PretaxIncome - IncomeTaxExpense = IncomeContinuingOps   (FASB ASC 740)
-- PretaxIncome less tax is consolidated, IncomeContinuingOps is the parent's share.  The bridge also holds against the
-- consolidated figure, or net income including NCI less discontinued operations, with or without equity-method income;
-- with the filed noncontrolling share added back (within 0.1%); and, for a REIT (SIC 6798), with a filed gain on the
-- sale of real estate shown after tax (within 0.1%).
INSERT INTO checks
WITH reported AS (
    SELECT pid, income_cont_ops AS v FROM fact_pivot
    UNION ALL
    SELECT pid, income_cont_ops_incl_nci FROM fact_pivot
    UNION ALL
    SELECT pid, net_income_incl_nci - coalesce(discontinued_ops_incl_nci, discontinued_ops, 0) FROM fact_pivot
),
add_back AS (
    SELECT pid, 0.0::DOUBLE AS v FROM fact_pivot
    UNION ALL
    SELECT pid, v FROM bridge WHERE kind = 'equity_method'
),
closed AS (
    SELECT p.pid
    FROM fact_pivot p JOIN reported r ON r.pid = p.pid JOIN add_back a ON a.pid = p.pid
    JOIN identities i ON i.identity_key = 'is_04_continuing_ops'
    WHERE abs(r.v - (p.pretax_income - p.tax_expense + a.v)) / nullif(abs(r.v), 0) <= i.tol
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN add_back a ON a.pid = p.pid
    WHERE abs((p.income_cont_ops + p.net_income_nci) - (p.pretax_income - p.tax_expense + a.v))
              <= 0.001 * abs(p.income_cont_ops + p.net_income_nci)
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN companies e ON e.cik = p.entity_id AND e.sic_code = '6798'
    JOIN reported r ON r.pid = p.pid JOIN add_back a ON a.pid = p.pid
    JOIN bridge g ON g.pid = p.pid AND g.kind = 'property_gain' AND g.span = p.pretax_span
    WHERE abs(r.v - (p.pretax_income - p.tax_expense + a.v + g.v)) <= 0.001 * abs(r.v)
)
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.income_cont_ops - (p.pretax_income - p.tax_expense)) / nullif(abs(p.income_cont_ops), 0) > i.tol
           AND abs(p.income_cont_ops - (p.pretax_income - p.tax_expense)) / nullif(abs(p.income_cont_ops), 0) <= 0.20
           AND abs(p.income_cont_ops - (p.pretax_income - p.tax_expense)) > 10000
           AND c.pid IS NULL, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_04_continuing_ops'
LEFT JOIN closed c ON c.pid = p.pid
WHERE p.pretax_income IS NOT NULL AND p.tax_expense IS NOT NULL AND p.income_cont_ops IS NOT NULL;

-- is_10 — ComprehensiveIncome = NetIncome + OtherComprehensiveIncome, all three the parent's share
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.comp_income - (p.net_income + p.oci)) / nullif(abs(p.comp_income), 0) > i.tol
           AND abs(p.comp_income - (p.net_income + p.oci)) / nullif(abs(p.comp_income), 0) <= 0.20
           AND abs(p.comp_income - (p.net_income + p.oci)) > 10000, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_10_comprehensive_income'
WHERE p.comp_income IS NOT NULL AND p.net_income IS NOT NULL AND p.oci IS NOT NULL;

-- is_11 — the same equation, all three consolidated (including noncontrolling interests)
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.comp_income_incl_nci - (p.net_income_incl_nci + p.oci_incl_nci)) / nullif(abs(p.comp_income_incl_nci), 0) > i.tol
           AND abs(p.comp_income_incl_nci - (p.net_income_incl_nci + p.oci_incl_nci)) / nullif(abs(p.comp_income_incl_nci), 0) <= 0.20
           AND abs(p.comp_income_incl_nci - (p.net_income_incl_nci + p.oci_incl_nci)) > 10000, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'is_11_comprehensive_income_consolidated'
WHERE p.comp_income_incl_nci IS NOT NULL AND p.net_income_incl_nci IS NOT NULL AND p.oci_incl_nci IS NOT NULL;

-- eps_01 — NetIncomeToCommon ≈ EPSBasic × WeightedAvgSharesBasic   (FASB ASC 260)
-- EPS is printed to the cent, so a gap within one cent per share always passes (XBRL 2.1 §4.6.6).  Also holds when a filed
-- allocation to participating securities, the filed parent net income, or the filed to-common net income of the diluted
-- computation brings the numerator to EPS × shares within half a cent per share.
INSERT INTO checks
WITH income AS (
    SELECT pid, net_income_to_common AS v FROM fact_pivot
    UNION ALL
    SELECT pid, net_income FROM fact_pivot WHERE net_income_span = eps_basic_span
),
allocation AS (
    SELECT pid, 0.0::DOUBLE AS v FROM fact_pivot
    UNION ALL
    SELECT b.pid, b.v FROM bridge b JOIN fact_pivot p ON p.pid = b.pid
    WHERE b.kind = 'participating' AND b.span = p.eps_basic_span
    UNION ALL
    SELECT b.pid, -b.v FROM bridge b JOIN fact_pivot p ON p.pid = b.pid
    WHERE b.kind = 'participating' AND b.span = p.eps_basic_span
),
closed AS (
    SELECT p.pid
    FROM fact_pivot p JOIN income n ON n.pid = p.pid JOIN allocation a ON a.pid = p.pid
    WHERE abs((n.v - a.v) - p.eps_basic * p.was_basic) <= 0.005 * p.was_basic
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN bridge b ON b.pid = p.pid AND b.kind = 'participating'
    WHERE abs((p.net_income_to_common - b.v) - p.eps_basic * p.was_basic) <= 0.005 * p.was_basic
    UNION
    SELECT p.pid
    FROM fact_pivot p JOIN bridge b ON b.pid = p.pid AND b.kind = 'net_income_diluted' AND b.span = p.eps_basic_span
    WHERE abs(b.v - p.eps_basic * p.was_basic) <= 0.005 * p.was_basic
)
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       coalesce(
               abs(p.net_income_to_common - p.eps_basic * p.was_basic) > 0.01 * p.was_basic
           AND abs(p.net_income_to_common - p.eps_basic * p.was_basic) / nullif(abs(p.net_income_to_common), 0) > i.tol
           AND abs(p.net_income_to_common - p.eps_basic * p.was_basic) / nullif(abs(p.net_income_to_common), 0) <= 0.05
           AND c.pid IS NULL, FALSE)
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'eps_01_basic_eps_consistency'
LEFT JOIN closed c ON c.pid = p.pid
WHERE p.eps_basic IS NOT NULL AND p.was_basic > 0 AND abs(p.net_income_to_common) > 1.0;

-- eps_03 — WeightedAvgSharesDiluted >= WeightedAvgSharesBasic   (FASB ASC 260-10-45)
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end, p.was_basic > p.was_diluted
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'eps_03_diluted_shares_ge_basic'
WHERE p.was_basic IS NOT NULL AND p.was_diluted IS NOT NULL;

-- ps_03 — the fiscal-period label is one of Q1, Q2, Q3, Q4, FY, TTM
INSERT INTO checks
SELECT i.identity_key, i.severity, p.entity_id, p.accession_id, p.period_end,
       p.fp NOT IN ('Q1', 'Q2', 'Q3', 'Q4', 'FY', 'TTM')
FROM fact_pivot p
JOIN identities i ON i.identity_key = 'ps_03_fiscal_period_valid'
WHERE p.fp <> '';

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
                                     <= greatest(1000, 0.001 * greatest(abs(s.liab), abs(s.total_equity))), FALSE)
                    AND NOT coalesce(abs(s.liab + s.parent_equity + coalesce(s.temp_equity, 0))
                                     <= greatest(1000, 0.001 * greatest(abs(s.liab), abs(s.parent_equity))), FALSE))), FALSE)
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
