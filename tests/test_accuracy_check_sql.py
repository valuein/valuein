"""The public accuracy script tests the equations it says it tests, and claims no more.

``scripts/accuracy/accuracy_check.sql`` tests the standard accounting equations of
``docs/accuracy/identities.json``. A concept name without rows would make an equation pass on
nothing, so the first checks are static; the last ones run the script with DuckDB on made-up filings.
"""

from __future__ import annotations

import json
import re
from collections.abc import Callable
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts/accuracy/accuracy_check.sql"
PAGES = ("docs/accuracy/README.md", "docs/accuracy/methodology.md")


def _read(rel: str) -> str:
    """Return the text of a repo file."""
    return (ROOT / rel).read_text(encoding="utf-8")


def _sql() -> str:
    """The script without its comments."""
    return re.sub(r"--[^\n]*", "", SCRIPT.read_text(encoding="utf-8"))


def _equations() -> dict[str, dict[str, str]]:
    """The published equations by key."""
    return {e["key"]: e for e in json.loads(_read("docs/accuracy/identities.json"))["equations"]}


def _formula_concepts(formula: str) -> set[str]:
    """The concept names of a plain formula."""
    return set(re.findall(r"[A-Z]\w{2,}", formula))


def test_each_equation_is_a_plain_statement() -> None:
    """Name, statement, formula and source: nothing on how an exception is treated."""
    for key, equation in _equations().items():
        assert set(equation) == {"key", "name", "statement", "formula", "source"}, key
        assert len(equation["formula"]) < 200, key


def test_every_equation_is_part_of_the_published_score() -> None:
    """The page says the script tests a part of the score's checks, so each key is one of them."""
    graded = {i["identity_key"] for i in json.loads(_read("docs/accuracy/baseline.json"))["identity_set"]["identities"]}
    published = set(_equations())
    assert sorted(published - graded) == []
    assert published != graded, "the pages say that the score uses more checks than the script"


def test_the_script_tests_exactly_the_published_equations() -> None:
    """One check per equation, on the concepts its formula names."""
    sql = _sql()
    checks = dict(re.findall(r"\('(\w+)', '(?:=|>=|>|= within a cent)',(.*?)\)(?=,\s*\(|\s*\) AS t)", sql, re.DOTALL))
    equations = _equations()
    assert sorted(checks) == sorted(equations)
    for key, body in checks.items():
        assert _formula_concepts(equations[key]["formula"]) <= set(re.findall(r"v\['(\w+)'\]", body)), key


def test_every_concept_name_is_in_the_catalog_and_is_read() -> None:
    """A name the catalog does not hold, or the script does not load, has no rows."""
    catalog = {c["name"] for c in json.loads(_read("docs/data_catalog.json"))["concepts"]}
    sql = _sql()
    used = set(re.findall(r"v\['(\w+)'\]", sql))
    loaded = set(re.findall(r"'(\w+)'", re.search(r"standard_concept IN \((.*?)\)", sql, re.DOTALL).group(1)))
    assert len(used) > 30, "the pattern no longer finds the concept names"
    assert sorted(used - catalog) == []
    assert used == loaded


def test_every_table_is_read_once() -> None:
    """The no-token sample allows 60 requests a minute: one read per table, and whole-file downloads."""
    sql = _sql()
    for table in ("fact", "filing", "entity", "index_membership"):
        assert sql.count(f"|| '/{table}')") == 1, table
    for rel in PAGES:
        assert 'duckdb -c "INSTALL httpfs" -c "LOAD httpfs" -c "SET force_download = true"' in _read(rel), rel


def test_no_page_says_the_score_can_be_reproduced() -> None:
    """The score uses more checks than the script: every page that offers the script says so."""
    for rel in (*PAGES, "scripts/accuracy/accuracy_check.sql"):
        text = " ".join(re.sub(r"[*]|^--", "", _read(rel), flags=re.MULTILINE).split())
        assert "does not reproduce the published score" in text, rel
    about = json.loads(_read("docs/accuracy/baseline.json"))["_about"]
    assert "does not reproduce this score" in about
    for rel in (*PAGES, "README.md", "ARCHITECTURE.md", "docs/METHODOLOGY.md", "docs/COMPLIANCE_AND_DDQ.md"):
        assert not re.search(r"re-?deriv(?:e|able)", _read(rel), re.IGNORECASE), rel


@pytest.fixture
def misses(tmp_path: Path) -> Callable[..., set[str]]:
    """Run the whole script on one made-up annual report and return the equations it misses."""
    duckdb = pytest.importorskip("duckdb")

    def run(tolerance: float | None = None, **lines: float) -> set[str]:
        con = duckdb.connect()
        con.execute("CREATE TABLE index_membership AS SELECT '1' AS cik, 'SP500' AS index_name")
        con.execute("CREATE TABLE entity AS SELECT '1' AS cik, 'Made-up Co' AS name")
        con.execute(
            "CREATE TABLE filing AS SELECT * FROM (VALUES "
            "('a-0', '1', '10-K', DATE '2024-12-31', TIMESTAMP '2025-02-14 21:00:00', 'https://example.com/0'), "
            "('a-1', '1', '10-K/A', DATE '2024-12-31', TIMESTAMP '2025-03-14 21:00:00', 'https://example.com/1')"
            ") AS t(accession_id, entity_id, form_type, report_date, accepted_at, filing_url)"
        )
        con.execute(
            "CREATE TABLE fact (accession_id VARCHAR, standard_concept VARCHAR, numeric_value DOUBLE, "
            "priority SMALLINT, period_start DATE, period_span_days INTEGER, "
            "entity_id VARCHAR DEFAULT '1', period_end DATE DEFAULT '2024-12-31')"
        )
        add = "INSERT INTO fact (accession_id, standard_concept, numeric_value, priority, period_start, period_span_days) VALUES "
        for name, value in lines.items():
            con.execute(add + "('a-1', ?, ?, 1, NULL, NULL)", [name, value])
            # None of these is the line of the year: a second row, a quarter, the report the later one replaced.
            con.execute(add + "('a-1', ?, 7e12, 0, NULL, NULL)", [name])
            con.execute(add + "('a-1', ?, 7e12, 1, DATE '2024-10-01', 91)", [name])
            con.execute(add + "('a-0', ?, -7e12, 1, NULL, NULL)", [name])
        for table in ("fact", "filing", "entity", "index_membership"):
            con.execute(f"COPY {table} TO '{tmp_path / table}' (FORMAT parquet)")
        con.execute(f"SET VARIABLE valuein_bucket_base = '{tmp_path}'")
        if tolerance is not None:
            con.execute(f"SET VARIABLE valuein_tolerance = {tolerance}")
        con.execute(SCRIPT.read_text(encoding="utf-8"))
        return {key for (key,) in con.execute("SELECT key FROM results WHERE NOT passed").fetchall()}

    return run


#: (equation, lines that miss it, lines that meet it). Every equation needs one.
CASES: dict[str, tuple[dict[str, float], dict[str, float]]] = {
    "bs_01_accounting_equation": (
        {"TotalAssets": 1000, "TotalLiabilities": 400, "TotalEquity": 500},
        {"TotalAssets": 1000, "TotalLiabilities": 400, "TotalEquity": 500, "TemporaryEquity": 100},
    ),
    "bs_02_assets_partition": (
        {"TotalAssets": 1000, "CurrentAssets": 400, "TotalNoncurrentAssets": 500},
        {"TotalAssets": 1000, "CurrentAssets": 400, "TotalNoncurrentAssets": 600},
    ),
    "bs_03_liabilities_partition": (
        {"TotalLiabilities": 1000, "TotalCurrentLiabilities": 400, "TotalNoncurrentLiabilities": 50},
        {"TotalLiabilities": 1000, "TotalCurrentLiabilities": 400, "TotalNoncurrentLiabilities": 600},
    ),
    "bs_04_liab_and_equity_eq_assets": (
        {"TotalAssets": 1000, "TotalLiabilitiesAndEquity": 1200},
        {"TotalAssets": 1000, "TotalLiabilitiesAndEquity": 1000},
    ),
    "bs_07_ppe_net": (
        {"PPENet": 900, "PPEGross": 1000, "AccumulatedDepreciation": 400},
        {"PPENet": 600, "PPEGross": 1000, "AccumulatedDepreciation": -400},
    ),
    "eq_01_total_parent_nci": (
        {"TotalEquity": 1000, "ParentEquity": 900},
        {"TotalEquity": 1000, "ParentEquity": 900, "NoncontrollingInterest": 100},
    ),
    "eq_02_parent_common_preferred": (
        {"ParentEquity": 1000, "CommonEquity": 900},
        {"ParentEquity": 1000, "CommonEquity": 900, "PreferredEquity": 100},
    ),
    "eq_03_temporary_split": (
        {"TemporaryEquity": 100, "TemporaryParentEquity": 60},
        {"TemporaryEquity": 100, "TemporaryParentEquity": 60, "TemporaryNoncontrollingInterest": 40},
    ),
    "eq_04_liab_temp_equity": (
        {"TotalLiabilitiesAndEquity": 1000, "TotalLiabilities": 400, "TotalEquity": 500},
        {"TotalLiabilitiesAndEquity": 1000, "TotalLiabilities": 400, "TotalEquity": 600},
    ),
    "is_01_gross_profit": (
        {"TotalRevenue": 1000, "CostOfRevenue": 600, "GrossProfit": 300},
        {"TotalRevenue": 1000, "CostOfRevenue": 600, "GrossProfit": 400},
    ),
    "is_04_continuing_ops": (
        {"PretaxIncome": 1000, "IncomeTaxExpense": 200, "IncomeContinuingOps": 500},
        {"PretaxIncome": 1000, "IncomeTaxExpense": 200, "IncomeContinuingOps": 500, "IncomeContinuingOpsIncludingNCI": 800},
    ),
    "is_10_comprehensive_income": (
        {"ComprehensiveIncome": 1000, "NetIncome": 500, "OtherComprehensiveIncome": 100},
        {"ComprehensiveIncome": 600, "NetIncome": 500, "OtherComprehensiveIncome": 100},
    ),
    "is_11_comprehensive_income_consolidated": (
        {"ComprehensiveIncomeIncludingNCI": 1000, "NetIncomeIncludingNCI": 500, "OtherComprehensiveIncomeIncludingNCI": 100},
        {"ComprehensiveIncomeIncludingNCI": 600, "NetIncomeIncludingNCI": 500, "OtherComprehensiveIncomeIncludingNCI": 100},
    ),
    "eps_01_basic_eps_consistency": (
        {"NetIncomeToCommon": 1000, "WeightedAvgSharesBasic": 400, "EPSBasic": 2.45},
        {"NetIncomeToCommon": 1000, "WeightedAvgSharesBasic": 400, "EPSBasic": 2.51},
    ),
    "eps_03_diluted_shares_ge_basic": (
        {"WeightedAvgSharesBasic": 400, "WeightedAvgSharesDiluted": 300},
        {"WeightedAvgSharesBasic": 400, "WeightedAvgSharesDiluted": 410},
    ),
    "cf_01_big_five": (
        {"NetChangeInCash": 350, "OperatingCashFlow": 500, "InvestingCashFlow": -300, "FinancingCashFlow": 100},
        {
            "NetChangeInCash": 360, "OperatingCashFlow": 500, "InvestingCashFlow": -300, "FinancingCashFlow": 100,
            "FXEffectOnCash": 50, "NetCashFlowDiscontinued": 20, "NetCashFlowOther": -10,
        },
    ),
    "sp_01_total_assets_positive": ({"TotalAssets": 0}, {"TotalAssets": 1}),
    "sp_03_cash_nonnegative": ({"CashAndEquivalents": -1}, {"CashAndEquivalents": 0}),
    "sp_06_total_debt_nonnegative": ({"TotalDebt": -1}, {"TotalDebt": 0}),
    "sp_07_inventory_nonnegative": ({"Inventory": -1}, {"Inventory": 0}),
    "sp_08_gross_profit_le_revenue": (
        {"TotalRevenue": 1000, "GrossProfit": 1100},
        {"TotalRevenue": 1000, "GrossProfit": 1000},
    ),
    "sp_09_cogs_nonnegative": ({"CostOfRevenue": -1}, {"CostOfRevenue": 0}),
}


def test_every_equation_has_a_case() -> None:
    """An equation without a made-up filing can stop working without anyone noticing."""
    assert sorted(CASES) == sorted(_equations())


@pytest.mark.parametrize("key", sorted(CASES))
def test_an_equation_misses_and_holds(misses: Callable[..., set[str]], key: str) -> None:
    """One made-up filing that breaks the equation, and one that meets every equation it can be tested on."""
    wrong, right = CASES[key]
    assert key in misses(**wrong)
    assert misses(**right) == set()


def test_an_equation_with_a_missing_line_is_not_tested(misses: Callable[..., set[str]]) -> None:
    """A line the filing does not state is never read as zero."""
    assert misses(TotalAssets=1000, TotalLiabilities=400) == set()


def test_the_tolerance_is_a_setting(misses: Callable[..., set[str]]) -> None:
    """Rounding passes by default, and an exact match can be asked for."""
    rounded = {"TotalAssets": 10_000.0, "TotalLiabilitiesAndEquity": 10_010.0}
    assert misses(**rounded) == set()
    assert misses(tolerance=0, **rounded) == {"bs_04_liab_and_equity_eq_assets"}


def test_the_workflow_installs_duckdb() -> None:
    """Without DuckDB the tests above are skipped, so the workflow that runs them must bring it."""
    assert re.search(r"--with 'duckdb[^']*'.* pytest tests", _read(".github/workflows/doc-integrity.yml"))
