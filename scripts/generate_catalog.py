"""
generate_catalog.py
===================
Generates the public-facing data catalog from the canonical standardized-concept
list published in the R2 ``manifest.json``.

Single source of truth
----------------------
The list of canonical ``fact.standard_concept`` values is no longer hardcoded in
this script.  It is sourced directly from the live, publicly readable R2 manifest
(no API token required):

    https://data.valuein.biz/v1/sample/manifest

The manifest carries a top-level ``standard_concepts`` key.  Two shapes are
supported:

  * **Rich shape (current contract)** — ``list[dict]``, each entry carrying::

        standard_concept, level, statement_type, category, definition,
        unit_default, is_flow, gaap_ifrs_comparable

    Fields the catalog does not print (reviewer, other vendors' codes) are ignored.

  * **Legacy shape** — ``list[str]`` of concept names only.  Name-only entries
    are surfaced with empty definition/category/statement_type so the catalog
    still lists them; re-run after the next data release to backfill the rich
    fields.

A definition says what a concept means, never how a value is chosen.  Each one goes
through ``scripts/public_text_gate.py`` (``clean_definition``) before it is printed, so
an upstream text cannot bring a matching rule into this repo.

Outputs:
  docs/data_catalog.md       — Human-readable Markdown for analysts and integration partners.
  docs/data_catalog.json     — Machine-readable JSON for SDK metadata and docs sites.
  docs/DATA_CATALOG.xlsx     — Excel workbook for financial analysts (updates sheet
                               "5. Standardized Concepts" and refreshes the generated date
                               on the Overview sheet; all other sheets are preserved).

Run from the repo root:
    uv run python scripts/generate_catalog.py

Override the manifest source for testing:
    VALUEIN_MANIFEST_URL=https://example/manifest uv run python scripts/generate_catalog.py

Re-run after a data release that adds or renames a concept: this script reflects
what the live manifest exposes, not a local copy.
"""

from __future__ import annotations

import hashlib
import json
import os
import urllib.error
import urllib.request
from datetime import date, datetime, timezone, UTC

import openpyxl
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter
from public_text_gate import cut

# ---------------------------------------------------------------------------
# Manifest source — the canonical standardized-concept list lives here.
# Publicly readable, no API token required.
# ---------------------------------------------------------------------------

DEFAULT_MANIFEST_URL = "https://data.valuein.biz/v1/sample/manifest"
_MANIFEST_TIMEOUT_SECONDS = 30

_DOCS_DIR = os.path.join(os.path.dirname(__file__), "..", "docs")

# Canonical statement-type ordering for the Markdown sections. Any
# statement_type returned by the manifest that is not listed here is appended
# afterwards in first-seen order; name-only/legacy concepts fall into the
# "Uncategorized" bucket which always sorts last.
_UNCATEGORIZED = "Uncategorized"
_STATEMENT_ORDER = [
    "Income Statement",
    "Balance Sheet",
    "Cash Flow Statement",
]


class CatalogError(RuntimeError):
    """Raised when the catalog cannot be generated (e.g. manifest unavailable
    or has not yet published any standardized concepts)."""


# ---------------------------------------------------------------------------
# Financial-ratio catalog, kept here because the manifest does not carry ratio
# definitions yet.  Update it when a release adds or renames a ratio.
#
# Each entry is ``(ratio_name, category, unit, ttm_available, description)``.
# TTM (trailing-twelve-month) rows exist ONLY where ``ttm_available=True``:
# profitability, per_share, liquidity, efficiency, leverage, valuation, three forensic
# scores, and the sector-percentile ranks of those ratios.  growth (CAGR) and
# the rest of forensic are annual-only (one snapshot per fiscal year).
# ---------------------------------------------------------------------------

# Categories whose ratios are materialized for BOTH FY and TTM periods.
_TTM_CATEGORIES = frozenset(
    {"profitability", "per_share", "liquidity", "efficiency", "leverage", "valuation"}
)
# Forensic ratios with TTM rows; the Piotroski and Beneish scores compare two fiscal years.
_TTM_FORENSIC = frozenset({"altman_z_prime", "altman_z_double_prime", "sloan_accruals"})

# Display order for the rendered Markdown / Excel sections.
_RATIO_CATEGORY_ORDER = [
    "profitability",
    "per_share",
    "liquidity",
    "efficiency",
    "leverage",
    "valuation",
    "forensic",
    "growth",
    "rank",
]

# Human-readable headings for each ratio category.
_RATIO_CATEGORY_LABELS = {
    "profitability": "Profitability",
    "per_share": "Per Share",
    "liquidity": "Liquidity",
    "efficiency": "Efficiency",
    "leverage": "Leverage",
    "valuation": "Reference values without a share price",
    "forensic": "Forensic",
    "growth": "Growth / CAGR",
    "rank": "Sector Percentile Ranks",
}

# --- profitability — TTM available -----------------------------------
_PROFITABILITY_RATIOS: list[tuple[str, str, str]] = [
    ("gross_profit_margin", "ratio", "Gross profit divided by revenue."),
    ("operating_margin", "ratio", "Operating income divided by revenue."),
    ("net_margin", "ratio", "Net income divided by revenue."),
    ("pretax_income_margin", "ratio", "Pre-tax income divided by revenue."),
    ("cost_of_revenue_margin", "ratio", "Cost of revenue divided by revenue."),
    (
        "opex_margin",
        "ratio",
        "Operating expenses as the income statement totals them, divided by revenue. A company that states no cost of sales, such as a utility or an online travel agency, has all its operating costs in that total.",
    ),
    ("da_margin", "ratio", "Depreciation & amortization divided by revenue."),
    ("interest_expense_margin", "ratio", "Interest expense divided by revenue."),
    ("net_interest_income_to_revenue", "ratio", "Net interest income divided by revenue."),
    (
        "net_interest_margin",
        "ratio",
        "Bank years only: net interest income divided by average total assets (the spread).",
    ),
    ("sga_margin", "ratio", "Selling, general & administrative expense divided by revenue."),
    (
        "total_expense_margin",
        "ratio",
        "All costs and expenses as the income statement totals them, cost of sales included, divided by revenue; revenue less operating income where no total is filed.",
    ),
    ("rd_margin", "ratio", "Research & development expense divided by revenue."),
    ("ocf_margin", "ratio", "Operating cash flow divided by revenue."),
    ("fcf_margin", "ratio", "Free cash flow divided by revenue."),
    ("roic", "ratio", "Return on invested capital — NOPAT divided by invested capital."),
    (
        "invested_capital",
        "USD",
        "Total assets less cash, short-term investments and non-interest-bearing current liabilities.",
    ),
    ("nopat", "USD", "Net operating profit after tax."),
    ("return_on_assets", "ratio", "Net income divided by average total assets."),
    (
        "return_on_equity",
        "ratio",
        "Net income to common shareholders divided by average common shareholders' equity.",
    ),
    (
        "return_on_parent_equity",
        "ratio",
        "Net income divided by average shareholders' equity, preferred stock included.",
    ),
    (
        "return_on_total_equity",
        "ratio",
        "Net income including noncontrolling interests divided by average total equity.",
    ),
    ("ebitda", "USD", "Earnings before interest, taxes, depreciation & amortization."),
    ("ebitda_margin", "ratio", "EBITDA divided by revenue."),
    ("roce", "ratio", "Return on capital employed — EBIT divided by capital employed."),
    ("roce_nopat", "ratio", "Return on capital employed computed on NOPAT instead of EBIT."),
    (
        "return_on_tangible_equity",
        "ratio",
        "Net income to common shareholders divided by year-end common equity less goodwill and intangible assets.",
    ),
    ("effective_tax_rate", "ratio", "Income-tax expense divided by pre-tax income."),
    ("tax_burden", "ratio", "DuPont tax burden — net income divided by pre-tax income."),
    ("interest_burden", "ratio", "DuPont interest burden — pre-tax income divided by EBIT."),
    ("fcf_conversion", "ratio", "Free cash flow divided by net income."),
    ("fcf_to_ebitda", "ratio", "Free cash flow divided by EBITDA."),
    ("payout_ratio", "ratio", "Dividends paid divided by net income."),
    ("retention_ratio", "ratio", "One minus the payout ratio (earnings retained)."),
    (
        "sustainable_growth_rate",
        "ratio",
        "ROE multiplied by the retention ratio — internally fundable growth.",
    ),
]

# --- per_share (11) — TTM available ---------------------------------------
_PER_SHARE_RATIOS: list[tuple[str, str, str]] = [
    (
        "book_value_per_share",
        "USD/share",
        "Common shareholders' equity divided by common shares outstanding at the balance date.",
    ),
    (
        "retained_earnings_per_share",
        "USD/share",
        "Retained earnings divided by diluted shares.",
    ),
    (
        "owner_earnings_per_share",
        "USD/share",
        "Owner earnings (Buffett definition) divided by diluted shares.",
    ),
    ("fcf_per_share", "USD/share", "Free cash flow divided by diluted shares."),
    (
        "dividends_per_share",
        "USD/share",
        "Cash dividends paid to common shareholders divided by diluted shares.",
    ),
    ("sales_per_share", "USD/share", "Revenue divided by diluted shares."),
    (
        "cash_per_share",
        "USD/share",
        "Cash, cash equivalents and short-term investments divided by diluted shares.",
    ),
    ("ebitda_per_share", "USD/share", "EBITDA divided by diluted shares."),
    (
        "tangible_book_value_per_share",
        "USD/share",
        "Common equity less goodwill and intangible assets, divided by common shares outstanding at the balance date.",
    ),
    ("eps_basic", "USD/share", "Basic earnings per share."),
    ("eps_diluted", "USD/share", "Diluted earnings per share."),
]

# --- liquidity (5) — TTM available ----------------------------------------
_LIQUIDITY_RATIOS: list[tuple[str, str, str]] = [
    ("current_ratio", "ratio", "Current assets divided by current liabilities."),
    (
        "quick_ratio",
        "ratio",
        "Current assets excluding inventory divided by current liabilities.",
    ),
    ("cash_ratio", "ratio", "Cash & equivalents divided by current liabilities."),
    ("working_capital", "USD", "Current assets minus current liabilities."),
    (
        "net_working_capital",
        "USD",
        "Current assets less cash, minus current liabilities less all debt due within a year.",
    ),
]

# --- efficiency (15) — TTM available --------------------------------------
_EFFICIENCY_RATIOS: list[tuple[str, str, str]] = [
    (
        "days_sales_outstanding",
        "days",
        "Average collection period on receivables, on the closing balance.",
    ),
    (
        "days_inventory_outstanding",
        "days",
        "Average days inventory is held before sale, on the closing balance.",
    ),
    (
        "days_payable_outstanding",
        "days",
        "Average days taken to pay suppliers, on the closing balance.",
    ),
    (
        "cash_conversion_cycle",
        "days",
        "DSO + DIO − DPO — days to convert investments into cash.",
    ),
    ("cash_to_earnings", "ratio", "Operating cash flow divided by net income."),
    (
        "capex_to_depreciation",
        "ratio",
        "Capital expenditure divided by depreciation and amortization.",
    ),
    ("capex_to_revenue", "ratio", "Capital expenditure divided by revenue."),
    ("asset_turnover", "ratio", "Revenue divided by average total assets."),
    ("equity_multiplier", "ratio", "DuPont leverage — average assets divided by average equity."),
    (
        "defensive_interval_ratio",
        "days",
        "Days of cost of revenue, SG&A and R&D covered by cash, short-term investments and receivables.",
    ),
    ("fixed_asset_turnover", "ratio", "Revenue divided by average net fixed assets."),
    ("inventory_turnover", "ratio", "Cost of revenue divided by average inventory."),
    ("receivables_turnover", "ratio", "Revenue divided by average receivables."),
    ("payables_turnover", "ratio", "Cost of revenue divided by average payables."),
    ("working_capital_turnover", "ratio", "Revenue divided by average working capital."),
]

# --- leverage (14) — TTM available ----------------------------------------
_LEVERAGE_RATIOS: list[tuple[str, str, str]] = [
    ("gross_debt", "USD", "Total interest-bearing debt (short + long term)."),
    ("net_debt", "USD", "Gross debt minus cash, cash equivalents and short-term investments."),
    (
        "net_debt_to_ebitda",
        "ratio",
        "Net debt (gross debt minus cash, cash equivalents and short-term investments) divided by EBITDA.",
    ),
    ("liabilities_to_assets", "ratio", "Total liabilities divided by total assets."),
    ("debt_to_assets", "ratio", "Gross debt divided by total assets."),
    (
        "debt_to_equity",
        "ratio",
        "Gross debt divided by total equity, noncontrolling interests included.",
    ),
    (
        "liabilities_to_equity",
        "ratio",
        "Total liabilities divided by total equity, noncontrolling interests included.",
    ),
    (
        "long_term_debt_to_equity",
        "ratio",
        "Long-term debt divided by total equity, noncontrolling interests included.",
    ),
    ("interest_coverage", "ratio", "EBIT divided by interest expense."),
    ("debt_to_capital", "ratio", "Gross debt divided by total capital (debt + equity)."),
    (
        "long_term_debt_to_capital",
        "ratio",
        "Long-term debt divided by total capital (all debt + equity).",
    ),
    ("ebitda_interest_coverage", "ratio", "EBITDA divided by interest expense."),
    ("cash_flow_to_debt", "ratio", "Operating cash flow divided by gross debt."),
    ("dividend_coverage", "ratio", "Net income divided by dividends paid."),
]

# --- valuation — TTM available; no share price in either --------------------
_VALUATION_RATIOS: list[tuple[str, str, str]] = [
    (
        "graham_number",
        "USD/share",
        "Graham number: square root of 22.5 x diluted EPS x book value per share.",
    ),
    (
        "ncav_per_share",
        "USD/share",
        "Net current asset value per share: current assets less all liabilities and preferred stock, divided by diluted shares.",
    ),
]

# --- forensic — TTM for _TTM_FORENSIC ----------------------------------
_FORENSIC_RATIOS: list[tuple[str, str, str]] = [
    ("piotroski_f_score", "score", "Piotroski F-Score (0–9) — fundamental strength."),
    ("altman_z_prime", "score", "Altman Z'-Score for private/non-listed manufacturers."),
    (
        "altman_z_double_prime",
        "score",
        "Altman Z''-Score for non-manufacturers / emerging markets.",
    ),
    (
        "beneish_m_score",
        "score",
        "Beneish M-Score: above -1.78 the accounts resemble those of known manipulators; a score, not a probability.",
    ),
    ("sloan_accruals", "ratio", "Sloan accrual ratio — accrual vs cash earnings quality."),
]

# --- growth / CAGR (60) — annual only, mechanically expanded ---------------
_GROWTH_BASE_METRICS: list[str] = [
    "revenue",
    "net_income",
    "gross_profit",
    "operating_income",
    "ebitda",
    "eps",
    "total_assets",
    "common_equity",
    "bvps",
    "owner_earnings",
    "fcfps",
    "dividends",
]
_GROWTH_HORIZONS_YEARS: tuple[int, ...] = (1, 3, 5, 7, 10)
_GROWTH_METRIC_LABELS: dict[str, str] = {
    "revenue": "revenue",
    "net_income": "net income",
    "gross_profit": "gross profit",
    "operating_income": "operating income",
    "ebitda": "EBITDA",
    "eps": "diluted EPS",
    "total_assets": "total assets",
    "common_equity": "common shareholders' equity",
    "bvps": "book value per share",
    "owner_earnings": "owner earnings",
    "fcfps": "free cash flow per share",
    "dividends": "dividends",
}

# --- sector percentile ranks (22, category='rank') — TTM where the ranked ratio has it --------
_SECTOR_PCTILE_BASE: list[str] = [
    "roic",
    "return_on_equity",
    "return_on_assets",
    "roce",
    "net_margin",
    "operating_margin",
    "gross_profit_margin",
    "ebitda_margin",
    "fcf_margin",
    "ocf_margin",
    "fcf_conversion",
    "debt_to_equity",
    "net_debt_to_ebitda",
    "current_ratio",
    "interest_coverage",
    "asset_turnover",
    "inventory_turnover",
    "revenue_cagr_5y",
    "net_income_cagr_5y",
    "eps_cagr_5y",
    "piotroski_f_score",
    "altman_z_double_prime",
]


def _build_ratios() -> list[dict]:
    """Assemble the full ratio catalog as a flat list of dicts.

    Each row carries a stable key set::

        ratio_name, category, unit, ttm_available (bool), description

    The growth/CAGR family (12 base metrics × 5 horizons = 60) and the
    sector-percentile family (22) are expanded mechanically here rather than
    hand-listed, matching the ``ratio`` table's naming convention.

    Returns:
        The catalog rows in category order (``_RATIO_CATEGORY_ORDER``), with
        each category preserving its source declaration order.
    """
    rows: list[dict] = []

    def _add(category: str, items: list[tuple[str, str, str]]) -> None:
        for ratio_name, unit, description in items:
            rows.append(
                {
                    "ratio_name": ratio_name,
                    "category": category,
                    "unit": unit,
                    "ttm_available": category in _TTM_CATEGORIES or ratio_name in _TTM_FORENSIC,
                    "description": description,
                }
            )

    _add("profitability", _PROFITABILITY_RATIOS)
    _add("per_share", _PER_SHARE_RATIOS)
    _add("liquidity", _LIQUIDITY_RATIOS)
    _add("efficiency", _EFFICIENCY_RATIOS)
    _add("leverage", _LEVERAGE_RATIOS)
    _add("valuation", _VALUATION_RATIOS)
    _add("forensic", _FORENSIC_RATIOS)

    # Growth / CAGR — expanded mechanically (12 × 5 = 60), annual-only.
    for metric in _GROWTH_BASE_METRICS:
        label = _GROWTH_METRIC_LABELS[metric]
        for years in _GROWTH_HORIZONS_YEARS:
            if years == 1:
                description = f"Year-over-year growth in {label} (the 1-year CAGR variant)."
            else:
                description = f"{years}-year compound annual growth rate of {label}."
            rows.append(
                {
                    "ratio_name": f"{metric}_cagr_{years}y",
                    "category": "growth",
                    "unit": "ratio",
                    "ttm_available": False,
                    "description": description,
                }
            )

    # Sector percentile ranks — expanded mechanically (22), for the periods the ranked ratio has.
    ttm_of = {row["ratio_name"]: row["ttm_available"] for row in rows}
    for base in _SECTOR_PCTILE_BASE:
        rows.append(
            {
                "ratio_name": f"{base}_sector_pctile",
                "category": "rank",
                "unit": "percentile",
                "ttm_available": ttm_of.get(base, False),
                "description": (
                    f"Share of the sector's other companies with a lower `{base}` on the day this "
                    "figure was filed, in [0, 1] (1 = the highest value in the sector, which is not "
                    "always the best one). Point-in-time: the sector in force that day and only "
                    "figures filed by then, companies that vanished later included."
                ),
            }
        )

    return rows


# Built once at import; consumed by the render functions below.
RATIOS: list[dict] = _build_ratios()

# Shared narrative used across all three output surfaces so they cannot drift.
_RATIO_FY_TTM_NOTE = (
    "The `ratio` table holds BOTH annual (`fiscal_period = 'FY'`, `is_ttm = false`) "
    "and trailing-twelve-month (`fiscal_period = 'TTM'`, `is_ttm = true`) rows per "
    "company. TTM is the sum/normalization of the latest four reported quarters, "
    "dated at the entity's most recent quarter close, so it is the most-current "
    "read; FY rows are dated at fiscal-year close. TTM rows exist ONLY for the "
    "profitability, per_share, liquidity, efficiency, leverage, and valuation categories, for "
    "`altman_z_prime`, `altman_z_double_prime` and `sloan_accruals`, and for the "
    "sector-percentile ranks of those ratios; everything else is annual-only. "
    "A ratio over an average balance uses the average of the opening and closing balance on "
    "annual rows, and the closing balance on trailing rows and in a company's first year. "
    "Money and per-share ratios are in the currency the company reports in (`ratio.currency`). "
    "Always filter on a single period (e.g. `WHERE is_ttm = FALSE`, or "
    "`WHERE fiscal_period = 'FY'`); a raw `read_table('ratio')` query that does NOT "
    "filter `is_ttm` / `fiscal_period` returns FY + TTM rows for the same metric and "
    "DOUBLE-COUNTS companies in a screen. The SDK SQL templates already filter by a "
    "single fiscal_period, so they are safe — this warning is for raw DuckDB queries."
)


# ---------------------------------------------------------------------------
# Manifest fetch + normalisation
# ---------------------------------------------------------------------------


def _manifest_url() -> str:
    """Return the manifest URL, honouring the VALUEIN_MANIFEST_URL override."""
    return (
        os.environ.get("VALUEIN_MANIFEST_URL", DEFAULT_MANIFEST_URL).strip() or DEFAULT_MANIFEST_URL
    )


def fetch_manifest(url: str | None = None) -> dict:
    """Fetch and parse the R2 manifest JSON.

    Args:
        url: Manifest URL. Defaults to ``VALUEIN_MANIFEST_URL`` or
            ``DEFAULT_MANIFEST_URL``.

    Returns:
        The parsed manifest as a dict.

    Raises:
        CatalogError: If the request fails or the body is not a JSON object.
    """
    target = url or _manifest_url()
    # A User-Agent is required: the endpoint answers 403 to the default
    # ``Python-urllib/x`` one.
    req = urllib.request.Request(
        target,
        headers={"Accept": "application/json", "User-Agent": "valuein-catalog-generator/1.0"},
    )
    try:
        with urllib.request.urlopen(req, timeout=_MANIFEST_TIMEOUT_SECONDS) as resp:
            raw = resp.read()
    except urllib.error.HTTPError as exc:  # pragma: no cover - network dependent
        raise CatalogError(
            f"Manifest request failed with HTTP {exc.code} for {target}: {exc.reason}"
        ) from exc
    except urllib.error.URLError as exc:  # pragma: no cover - network dependent
        raise CatalogError(f"Could not reach the manifest at {target}: {exc.reason}") from exc

    try:
        manifest = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise CatalogError(f"Manifest at {target} returned invalid JSON: {exc}") from exc

    if not isinstance(manifest, dict):
        raise CatalogError(
            f"Manifest at {target} is not a JSON object (got {type(manifest).__name__})."
        )
    return manifest


def normalise_concepts(raw: object) -> list[dict]:
    """Normalise the manifest ``standard_concepts`` value into catalog rows.

    Handles BOTH manifest shapes:

      * ``dict`` entries (rich contract) — full fields are carried through.
      * ``str`` entries (legacy contract) — treated as name-only; definition,
        statement_type and category are left empty.

    Each returned row has a stable set of keys regardless of input shape::

        name, statement, category, unit, level, is_flow, definition,
        gaap_ifrs_comparable, reviewed, review_confidence

    Rows are sorted by concept name (case-insensitive).

    Args:
        raw: The raw ``manifest["standard_concepts"]`` value.

    Returns:
        A sorted list of normalised concept rows.

    Raises:
        CatalogError: If ``raw`` is missing/null/empty, or any entry is an
            unsupported type.
    """
    if raw is None:
        raise CatalogError(
            "Manifest field 'standard_concepts' is null: the concept list is not "
            "published yet. Re-run this script after the next data release."
        )
    if not isinstance(raw, list):
        raise CatalogError(
            f"Manifest field 'standard_concepts' must be a list (got {type(raw).__name__})."
        )
    if not raw:
        raise CatalogError(
            "Manifest field 'standard_concepts' is empty: the concept list is not "
            "published yet. Re-run this script after the next data release."
        )

    rows: list[dict] = []
    for entry in raw:
        if isinstance(entry, str):
            name = entry.strip()
            if not name:
                continue
            rows.append(_blank_row(name))
        elif isinstance(entry, dict):
            name = str(entry.get("standard_concept", "")).strip()
            if not name:
                # Skip malformed rich entries that carry no name.
                continue
            rows.append(
                {
                    "name": name,
                    "statement": _clean(entry.get("statement_type")),
                    "category": _clean(entry.get("category")),
                    "unit": _clean(entry.get("unit_default")),
                    "level": _clean(entry.get("level")),
                    "is_flow": entry.get("is_flow"),
                    "definition": clean_definition(name, _clean(entry.get("definition"))),
                    "gaap_ifrs_comparable": _clean(entry.get("gaap_ifrs_comparable")),
                    # 1.0 = the concept passed our automated checks, 0.7 = provisional.
                    "reviewed": entry.get("reviewed"),
                    "review_confidence": entry.get("review_confidence"),
                }
            )
        else:
            raise CatalogError(
                "Unsupported entry in 'standard_concepts': expected str or dict, "
                f"got {type(entry).__name__}."
            )

    if not rows:
        raise CatalogError(
            "Manifest 'standard_concepts' contained no usable concept names. "
            "Re-run this script after the next data release."
        )

    rows.sort(key=lambda r: r["name"].lower())
    return rows


def _blank_row(name: str) -> dict:
    """Build a name-only catalog row for a legacy ``list[str]`` entry."""
    return {
        "name": name,
        "statement": "",
        "category": "",
        "unit": "",
        "level": "",
        "is_flow": None,
        "definition": "",
        "gaap_ifrs_comparable": "",
        "reviewed": None,
        "review_confidence": None,
    }


#: Definitions the catalog prints in its own words, because the published text says how the
#: value is chosen: concept -> (hash of the published text, the words printed instead).  An
#: entry applies to that exact text only, so a corrected definition upstream wins by itself;
#: delete the entry then.  Hash of a text: ``text_hash``.
REWORDED: dict[str, tuple[str, str]] = {
    "AociOtherChange": (
        "2b58e6b623e5",
        (
            "A change of the accumulated-OCI balance in the year that is not other comprehensive income (the "
            "cumulative effect of a new accounting standard, the purchase of a noncontrolling interest), at its "
            "filed value."
        ),
    ),
    "CAPEX": (
        "74dcd89575ff",
        (
            "Capital expenditure — purchases of property, plant and equipment (us-gaap and IFRS). For a filer "
            "that reports only its purchases of productive assets, that figure, which also includes intangible "
            "and other productive assets."
        ),
    ),
    "DeferredTaxAssetsLiabNet": (
        "fc52b55ff0da",
        (
            "Net deferred tax position (DTA − DTL) reported as a single line. Most filers net everything to "
            "noncurrent after ASU 2015-17; the older current and noncurrent split is included here."
        ),
    ),
    "InvesteeComprehensiveIncome": (
        "454be99b5e64",
        (
            "The company's share of an equity-method investee's comprehensive income, a line some filers print "
            "between the total OCI and their comprehensive income. Present only where the statement prints it."
        ),
    ),
    "NetCashFlowDiscontinued": (
        "0e5c9a04aec5",
        (
            "The single cash-flow line for discontinued operations, or for cash moved to held-for-sale "
            "businesses, that a filer prints OUTSIDE its operating, investing and financing sections. It is a "
            "term of NetChangeInCash beside the three section totals and FXEffectOnCash. Discontinued lines "
            "INSIDE a section are OperatingCashFlowDiscontinued and its siblings."
        ),
    ),
    "PreferredDividendsAndAdjustments": (
        "7f636d46b863",
        (
            "Everything between net income and income available to common shareholders: preferred dividends plus "
            "deemed dividends, redemption premiums and accretion."
        ),
    ),
    "PreferredEquity": (
        "cf0c217e36fb",
        "Preferred stock as filed, at its carrying value where reported. Part of ParentEquity.",
    ),
    "SubscriptionRevenue": (
        "ad371cc693c7",
        (
            "Recurring revenue from SaaS subscriptions. Not a standard XBRL tag: companies report it under their "
            "own, so it is usually missing."
        ),
    ),
    "TotalDebt": (
        "33b4826926a5",
        (
            "All interest-bearing debt on the balance sheet: short-term borrowings, commercial paper, the current "
            "part of long-term debt and long-term debt; leases only where the filer prints them in a debt line. "
            "The filer's own total or the sum of its debt lines."
        ),
    ),
    "TotalRevenue": (
        "22af8ddac5cb",
        (
            "Total revenue as the filing's income statement prints it. Where the statement deducts excise tax, "
            "allowances or a provision for bad debts and prints a net revenue line above the costs, that net line "
            "is the revenue. Never a segment, a product line or a figure of a note."
        ),
    ),
}


def text_hash(text: str) -> str:
    """Return the key of a published definition in ``REWORDED``, blind to line breaks."""
    return hashlib.sha256(" ".join(text.split()).encode()).hexdigest()[:12]


def clean_definition(name: str, definition: str) -> str:
    """Return a concept's definition without the parts that say how a value is chosen.

    Args:
        name: The concept's name.
        definition: Its text in the manifest.
    """
    published, reworded = REWORDED.get(name, ("", ""))
    if published == text_hash(definition):
        return reworded
    return cut(definition, data_text=True)


def _clean(value: object) -> str:
    """Coerce a manifest value to a trimmed string ('' for None)."""
    if value is None:
        return ""
    return str(value).strip()


def _statement_order(concepts: list[dict]) -> list[str]:
    """Build the section order: canonical statements first, then any others
    seen in the manifest, with the catch-all bucket always last."""
    seen: list[str] = []
    for c in concepts:
        stmt = c["statement"] or _UNCATEGORIZED
        if stmt not in seen:
            seen.append(stmt)
    ordered = [s for s in _STATEMENT_ORDER if s in seen]
    ordered += [s for s in seen if s not in _STATEMENT_ORDER and s != _UNCATEGORIZED]
    if _UNCATEGORIZED in seen:
        ordered.append(_UNCATEGORIZED)
    return ordered


# ---------------------------------------------------------------------------
# Generation
# ---------------------------------------------------------------------------


def generate(url: str | None = None) -> tuple[str, str, str]:
    """Generate all three catalog outputs from the live manifest.

    Args:
        url: Optional manifest URL override (defaults to env / built-in).

    Returns:
        ``(md_path, json_path, xlsx_path)``.

    Raises:
        CatalogError: If the manifest is unreachable or has not published the
            standardized-concept list.
    """
    source = url or _manifest_url()
    manifest = fetch_manifest(source)
    concepts = normalise_concepts(manifest.get("standard_concepts"))
    print(f"Sourced {len(concepts)} standardized concepts from {source}")
    print(f"Embedded {len(RATIOS)} financial ratios (not in the manifest)")

    os.makedirs(_DOCS_DIR, exist_ok=True)
    md_path = os.path.normpath(os.path.join(_DOCS_DIR, "data_catalog.md"))
    json_path = os.path.normpath(os.path.join(_DOCS_DIR, "data_catalog.json"))
    xlsx_path = os.path.normpath(os.path.join(_DOCS_DIR, "DATA_CATALOG.xlsx"))
    _write_markdown(md_path, concepts, source)
    _write_json(json_path, concepts, source)
    _update_xlsx(xlsx_path, concepts)
    print(f"Generated {md_path}")
    print(f"Generated {json_path}")
    print(f"Updated   {xlsx_path}")
    return md_path, json_path, xlsx_path


def _ratios_by_category() -> dict[str, list[dict]]:
    """Group ``RATIOS`` by category, preserving category display order."""
    grouped: dict[str, list[dict]] = {cat: [] for cat in _RATIO_CATEGORY_ORDER}
    for row in RATIOS:
        grouped.setdefault(row["category"], []).append(row)
    return grouped


def _write_markdown(path: str, concepts: list[dict], source: str) -> None:
    today = date.today().isoformat()
    by_statement: dict[str, list[dict]] = {}
    for c in concepts:
        by_statement.setdefault(c["statement"] or _UNCATEGORIZED, []).append(c)

    lines: list[str] = [
        "# Valuein Data Catalog",
        "",
        f"> **Last updated**: {today}  ",
        f"> **Standardized concepts**: {len(concepts)}  ",
        "> **Historical coverage**: fundamentals from 1993 (EDGAR floor) – present",
        "",
        "---",
        "",
        "## Overview",
        "",
        (
            "Valuein maps the XBRL tags of SEC EDGAR filings to the canonical financial concepts "
            "listed below.  Every fact in the dataset carries:"
        ),
        "",
        (
            "- `standard_concept` — the canonical name from this catalog, or `'Other'` when the tag is "
            "not mapped: exclude `'Other'` from screens that compare companies"
        ),
        (
            "- `confidence_score` — 0.0 to 1.0, where 1.0 means no evidence against the figure (see the "
            "`fact` table in [schema.json](schema.json))"
        ),
        "",
        "---",
        "",
    ]

    for stmt in _statement_order(concepts):
        stmt_concepts = by_statement.get(stmt, [])
        if not stmt_concepts:
            continue
        lines += [f"## {stmt}", ""]
        for c in stmt_concepts:
            lines += [f"### `{c['name']}`", ""]
            meta: list[str] = []
            if c["unit"]:
                meta.append(f"**Unit:** {c['unit']}")
            if c["category"]:
                meta.append(f"**Category:** {c['category']}")
            if c["is_flow"] is not None:
                meta.append(f"**Flow:** {'yes' if c['is_flow'] else 'no'}")
            if meta:
                lines += ["  ·  ".join(meta), ""]
            if c["definition"]:
                lines += [c["definition"], ""]

    lines += _markdown_ratio_lines()

    lines += [
        "---",
        "",
        (
            "*This catalog is generated from the live Valuein manifest "
            f"(`{source}`). It describes what each concept represents.*"
        ),
        "",
    ]

    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def _markdown_ratio_lines() -> list[str]:
    """Render the additive ``## Financial Ratios`` Markdown section.

    Grouped by category; each ratio shows its unit + TTM availability + a short
    description.  Preceded by the FY-vs-TTM narrative so users do not write a
    double-counting raw query.
    """
    grouped = _ratios_by_category()
    ttm_count = sum(1 for r in RATIOS if r["ttm_available"])
    lines: list[str] = [
        "---",
        "",
        "## Financial Ratios",
        "",
        (
            f"The `ratio` table (`ratio.parquet`) holds **{len(RATIOS)} financial ratios** per company, spanning "
            "profitability, per-share, liquidity, efficiency, leverage, forensic, "
            "growth/CAGR, and sector-percentile ranks."
        ),
        "",
        "### Annual (FY) vs Trailing-Twelve-Month (TTM)",
        "",
        _RATIO_FY_TTM_NOTE,
        "",
        (
            "Each `ratio` row carries: `entity_id`, `ratio_name`, `category`, `value`, "
            "`unit`, `period_end`, `fiscal_year`, `fiscal_period` (`'FY'` | `'TTM'`), "
            "`is_ttm` (bool), `confidence_score`, `accepted_at`, `computed_at`, `ingested_at`. "
            f"Of the {len(RATIOS)} ratios, {ttm_count} are materialized for both FY and "
            f"TTM; the remaining {len(RATIOS) - ttm_count} are annual-only. "
            "`ratio` is append-on-restatement: `accepted_at` is the PIT vintage "
            "(max(accepted_at) of the input facts). Filter `accepted_at <= as_of` then "
            "take the latest vintage to avoid look-ahead bias, mirroring `fact.accepted_at`; "
            "a `*_sector_pctile` rank row carries the time of the ratio it ranks."
        ),
        "",
    ]

    for category in _RATIO_CATEGORY_ORDER:
        rows = grouped.get(category, [])
        if not rows:
            continue
        label = _RATIO_CATEGORY_LABELS.get(category, category)
        with_ttm = sum(bool(row["ttm_available"]) for row in rows)
        if with_ttm == len(rows):
            ttm_flag = "TTM available"
        else:
            ttm_flag = f"TTM for {with_ttm} of them" if with_ttm else "annual-only (no TTM)"
        lines += [
            f"### {label}",
            "",
            f"*{len(rows)} ratios · {ttm_flag}*",
            "",
            "| Ratio | Unit | TTM | Description |",
            "|-------|------|-----|-------------|",
        ]
        for row in rows:
            ttm = "yes" if row["ttm_available"] else "no"
            lines.append(
                f"| `{row['ratio_name']}` | {row['unit']} | {ttm} | {row['description']} |"
            )
        lines.append("")

    return lines


def _write_json(path: str, concepts: list[dict], source: str) -> None:
    payload = {
        "generated": date.today().isoformat(),
        "source": source,
        "concept_count": len(concepts),
        "concepts": concepts,
        "ratio_count": len(RATIOS),
        "ttm_note": _RATIO_FY_TTM_NOTE,
        "ratios": RATIOS,
    }
    with open(path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2, ensure_ascii=False)
        f.write("\n")


def _update_xlsx(path: str, concepts: list[dict]) -> None:
    """Add/replace the 'Standardized Concepts' sheet and refresh the Overview date."""
    wb = openpyxl.load_workbook(path)

    # --- Refresh generated date on the Overview sheet -------------------------
    overview = wb["1. Overview"]
    for row in overview.iter_rows():
        for cell in row:
            if cell.value == "Generated:" or (
                isinstance(cell.value, str) and cell.value.startswith("Generated:")
            ):
                # Value is in the next column
                next_cell = overview.cell(row=cell.row, column=cell.column + 1)
                next_cell.value = datetime.now(UTC).strftime("%Y-%m-%d %H:%M UTC")
                break

    _write_connectivity_sheet(wb["2. Connectivity Guide"])
    _write_schema_sheet(wb["3. Schema Inventory"])

    # --- Build (or replace) sheet "5. Standardized Concepts" -----------------
    sheet_name = "5. Standardized Concepts"
    if sheet_name in wb.sheetnames:
        del wb[sheet_name]
    ws = wb.create_sheet(sheet_name)

    # Styles matching the existing workbook
    header_fill = PatternFill("solid", fgColor="4A148C")  # deep purple
    header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
    header_align = Alignment(horizontal="left", vertical="center", wrap_text=False)

    alt_fill = PatternFill("solid", fgColor="F3E5F5")  # very light purple for alternating rows
    body_font = Font(name="Calibri", size=11)
    wrap_align = Alignment(horizontal="left", vertical="top", wrap_text=True)
    top_align = Alignment(horizontal="left", vertical="top", wrap_text=False)

    # Column definitions: (header, width, attr)
    columns = [
        ("standard_concept", 28, "name"),
        ("Financial Statement", 22, "statement"),
        ("Category", 22, "category"),
        ("Unit", 14, "unit"),
        ("Review Confidence", 16, "review_confidence"),
        ("Definition", 80, "definition"),
    ]

    # Header row
    for col_idx, (header, width, _) in enumerate(columns, start=1):
        cell = ws.cell(row=1, column=col_idx, value=header)
        cell.font = header_font
        cell.fill = header_fill
        cell.alignment = header_align
        ws.column_dimensions[get_column_letter(col_idx)].width = width

    ws.row_dimensions[1].height = 20
    ws.freeze_panes = "A2"

    # Data rows
    for row_idx, concept in enumerate(concepts, start=2):
        is_alt = row_idx % 2 == 0
        fill = alt_fill if is_alt else PatternFill(fill_type=None)

        for col_idx, (_, _, attr) in enumerate(columns, start=1):
            cell = ws.cell(row=row_idx, column=col_idx, value=concept[attr])
            cell.font = body_font
            cell.fill = fill
            # Definition column wraps; others stay single-line
            cell.alignment = wrap_align if attr == "definition" else top_align

        ws.row_dimensions[row_idx].height = 60  # tall enough for wrapped definitions

    # Add a footer note below the data
    footer_row = len(concepts) + 3
    footer_cell = ws.cell(
        row=footer_row,
        column=1,
        value="standard_concept = 'Other' means the tag was not mapped: leave it out of comparisons.",
    )
    footer_cell.font = Font(name="Calibri", size=10, italic=True, color="757575")
    footer_cell.alignment = Alignment(horizontal="left")

    # --- Build (or replace) the additive 'Financial Ratios' sheet ------------
    _write_ratios_sheet(wb)

    wb.save(path)


def _write_connectivity_sheet(ws: openpyxl.worksheet.worksheet.Worksheet) -> None:
    """Fill the 'Connectivity Guide' sheet: how to read the data, without and with a token."""
    cells = {
        "B8": "Access",
        "C8": "How to connect",
        "B9": "Free sample (no token)",
        "C9": (
            'Python: pip install "valuein-sdk>=1.0.0"\n'
            "Parquet over HTTPS: https://data.valuein.biz/v1/sample/{table}\n"
            "Tables: https://data.valuein.biz/v1/sample/manifest.json"
        ),
        "B11": "Your plan (Bearer token)",
        "C11": (
            "Python: the same package, with VALUEIN_API_KEY set\n"
            "Parquet over HTTPS: https://data.valuein.biz (plans: https://data.valuein.biz/v1/plans)\n"
            "AI agents (MCP): https://mcp.valuein.biz/mcp"
        ),
    }
    for ref, value in cells.items():
        ws[ref].value = value


def _write_schema_sheet(ws: openpyxl.worksheet.worksheet.Worksheet) -> None:
    """Fill the 'Schema Inventory' sheet from ``docs/schema.json``: one row per table."""
    with open(os.path.join(_DOCS_DIR, "schema.json"), encoding="utf-8") as f:
        tables: dict[str, dict] = json.load(f)["tables"]
    ws.delete_rows(2, ws.max_row)
    for col, header in enumerate(("Table", "Columns", "Description"), start=1):
        ws.cell(row=1, column=col).value = header
    if ws.max_column > 3:
        ws.delete_cols(4, ws.max_column - 3)
    ws.column_dimensions["C"].width = 120
    for row, (name, table) in enumerate(tables.items(), start=2):
        ws.cell(row=row, column=1, value=name)
        ws.cell(row=row, column=2, value=len(table["columns"]))
        cell = ws.cell(row=row, column=3, value=table["description"])
        cell.alignment = Alignment(vertical="top", wrap_text=True)


def _write_ratios_sheet(wb: openpyxl.workbook.workbook.Workbook) -> None:
    """Add/replace a 'Financial Ratios' worksheet.

    Purely additive — every existing sheet (Overview, the concept sheets, etc.)
    is preserved.  Mirrors the styling of the Standardized Concepts sheet.
    """
    sheet_name = "Financial Ratios"
    if sheet_name in wb.sheetnames:
        del wb[sheet_name]
    ws = wb.create_sheet(sheet_name)

    header_fill = PatternFill("solid", fgColor="4A148C")  # deep purple
    header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
    header_align = Alignment(horizontal="left", vertical="center", wrap_text=False)

    alt_fill = PatternFill("solid", fgColor="F3E5F5")  # very light purple
    body_font = Font(name="Calibri", size=11)
    wrap_align = Alignment(horizontal="left", vertical="top", wrap_text=True)
    top_align = Alignment(horizontal="left", vertical="top", wrap_text=False)

    # --- Narrative banner rows (FY vs TTM) -----------------------------------
    note_cell = ws.cell(row=1, column=1, value="Financial Ratios — FY vs TTM")
    note_cell.font = Font(name="Calibri", size=12, bold=True, color="4A148C")
    ws.merge_cells(start_row=1, start_column=1, end_row=1, end_column=5)

    banner = ws.cell(row=2, column=1, value=_RATIO_FY_TTM_NOTE)
    banner.font = Font(name="Calibri", size=10, italic=True, color="424242")
    banner.alignment = Alignment(horizontal="left", vertical="top", wrap_text=True)
    ws.merge_cells(start_row=2, start_column=1, end_row=2, end_column=5)
    ws.row_dimensions[2].height = 120

    header_row = 3
    data_start = header_row + 1

    columns = [
        ("ratio_name", 32, "ratio_name"),
        ("Category", 20, "category"),
        ("Unit", 14, "unit"),
        ("TTM Available", 16, "ttm_available"),
        ("Description", 80, "description"),
    ]

    for col_idx, (header, width, _) in enumerate(columns, start=1):
        cell = ws.cell(row=header_row, column=col_idx, value=header)
        cell.font = header_font
        cell.fill = header_fill
        cell.alignment = header_align
        ws.column_dimensions[get_column_letter(col_idx)].width = width
    ws.row_dimensions[header_row].height = 20
    ws.freeze_panes = f"A{data_start}"

    for offset, ratio in enumerate(RATIOS):
        row_idx = data_start + offset
        is_alt = row_idx % 2 == 0
        fill = alt_fill if is_alt else PatternFill(fill_type=None)
        for col_idx, (_, _, attr) in enumerate(columns, start=1):
            raw = ratio[attr]
            value = ("yes" if raw else "no") if attr == "ttm_available" else raw
            cell = ws.cell(row=row_idx, column=col_idx, value=value)
            cell.font = body_font
            cell.fill = fill
            cell.alignment = wrap_align if attr == "description" else top_align

    footer_row = data_start + len(RATIOS) + 1
    footer_cell = ws.cell(
        row=footer_row,
        column=1,
        value=(
            "TTM rows exist only for profitability, per_share, liquidity, efficiency, "
            "and leverage. Filter fiscal_period ('FY' | 'TTM') / is_ttm to avoid "
            "double-counting in raw queries."
        ),
    )
    footer_cell.font = Font(name="Calibri", size=10, italic=True, color="757575")
    footer_cell.alignment = Alignment(horizontal="left")


if __name__ == "__main__":
    generate()
