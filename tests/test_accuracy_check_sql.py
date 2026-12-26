"""The public accuracy script tests the rules the published figure was graded against.

``scripts/accuracy/accuracy_check.sql`` is how a customer re-derives the accuracy figure. A
concept name without rows makes an identity pass on nothing, and a missing identity or a wider
tolerance raises the figure, both without an error message. The first checks are static: they read
the script, ``docs/data_catalog.json`` and ``docs/accuracy/identities.json``. The last ones run the
script with DuckDB on made-up filings.
"""

from __future__ import annotations

import json
import re
from collections.abc import Callable
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts/accuracy/accuracy_check.sql"

#: Columns that read every tag of a line on purpose: sp_11 asks for the largest revenue tag.
ALL_TAGS = {"revenue_max"}

#: One fact row: (concept, standard_concept, priority, value, data_quality).
Row = tuple[str, str, int, float, str]
#: A balance sheet printed in millions: the parts miss the total by one million, which is rounding.
ROUNDED: list[Row] = [
    (
        "us-gaap:StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest",
        "TotalEquity", 1, 5_003e6, "standard",
    ),
    ("us-gaap:StockholdersEquity", "ParentEquity", 1, 4_000e6, "standard"),
    ("us-gaap:MinorityInterest", "NoncontrollingInterest", 1, 1_002e6, "standard"),
]
#: Property lines whose gap (5 % of gross) is as large as the filing's land.
PROPERTY: list[Row] = [
    ("us-gaap:PropertyPlantAndEquipmentNet", "PPENet", 1, 650e6, "standard"),
    ("us-gaap:PropertyPlantAndEquipmentGross", "PPEGross", 1, 1_000e6, "standard"),
    ("us-gaap:AccumulatedDepreciation", "AccumulatedDepreciation", 1, 400e6, "standard"),
]
EQ_01 = "eq_01_total_parent_nci"


def _sql() -> str:
    """The script without its comments."""
    return re.sub(r"--[^\n]*", "", SCRIPT.read_text(encoding="utf-8"))


def _concepts(sql: str) -> set[str]:
    """Every name the SQL compares ``standard_concept`` with (``'Other'`` marks an unmapped row)."""
    names = set(re.findall(r"standard_concept\s*=\s*'(\w+)'", sql))
    for group in re.findall(r"standard_concept\s+IN\s*\(([^)]*)\)", sql):
        names |= set(re.findall(r"'(\w+)'", group))
    return names - {"Other"}


def _error_identities() -> dict[str, tuple[str, float, str]]:
    """The identities that can count against a filing: key -> (tolerance mode, tolerance, severity)."""
    doc = json.loads((ROOT / "docs/accuracy/identities.json").read_text(encoding="utf-8"))
    return {
        i["key"]: (i["tolerance_mode"], i["tolerance_value"], i["severity"])
        for i in doc["identities"]
        if i["severity"] == "error"
    }


def _listed_identities(sql: str) -> dict[str, tuple[str, float, str]]:
    """The rows of the script's own ``identities`` table."""
    rows = re.findall(r"\(\s*'(\w+)',\s*'(\w+)',\s*([0-9.]+),\s*'(\w+)'\s*\)", sql)
    return {key: (mode, float(tolerance), severity) for key, mode, tolerance, severity in rows}


def test_every_concept_name_is_in_the_catalog() -> None:
    """A name the catalog does not hold has no rows, so its identity would pass on nothing."""
    catalog = json.loads((ROOT / "docs/data_catalog.json").read_text(encoding="utf-8"))
    names = _concepts(_sql())
    assert len(names) > 20, "the pattern no longer finds the concept names"
    assert sorted(names - {c["name"] for c in catalog["concepts"]}) == []


def test_every_error_identity_is_checked() -> None:
    """Each error-severity identity of identities.json has a check in the script, and no other rule has."""
    published = set(_error_identities())
    checked = re.findall(r"i\.identity_key = '(\w+)'\s*(?:JOIN|LEFT JOIN|CROSS JOIN|WHERE|;)", _sql())
    assert sorted(published - set(checked)) == [], "identities the figure depends on are not tested"
    assert sorted(set(checked) - published) == [], "the script tests a rule that is not published"


def test_keys_tolerances_and_severities_are_the_published_ones() -> None:
    """The script's list of rules equals identities.json, so neither can loosen alone."""
    assert _listed_identities(_sql()) == _error_identities()


def test_equations_read_the_elected_row() -> None:
    """Where a filing tags one line several times, an equation reads the elected row (priority 1)."""
    columns = re.findall(
        r"MAX\(CASE WHEN ([^)]*?standard_concept = '\w+'[^)]*?) THEN f\.\w+ END\) AS (\w+)",
        re.sub(r"[ \t]+", " ", _sql()),
    )
    assert len(columns) > 30, "the pattern no longer finds the pivot columns"
    loose = {name for condition, name in columns if "priority = 1" not in condition}
    assert loose == ALL_TAGS


def test_every_table_is_read_once() -> None:
    """The no-token sample allows 60 requests a minute: one read per table, and whole-file downloads."""
    sql = _sql()
    for table in ("fact", "filing", "entity", "index_membership"):
        assert sql.count(f"|| '/{table}')") == 1, table
    for rel in ("docs/accuracy/README.md", "docs/accuracy/methodology.md"):
        text = (ROOT / rel).read_text(encoding="utf-8")
        assert 'duckdb -c "INSTALL httpfs" -c "LOAD httpfs" -c "SET force_download = true"' in text, rel


def test_methodology_counts_match_the_published_rules() -> None:
    """The families table in methodology.md counts the rules of identities.json."""
    families = {
        "Balance sheet": "balance_sheet",
        "Income statement": "income",
        "EPS / shares": "eps_shares",
        "Cash flow": "cash_flow",
        "Cross-statement": "cross_statement",
        "Period shape": "period_shape",
        "Sign plausibility": "sign_plausibility",
    }
    doc = json.loads((ROOT / "docs/accuracy/identities.json").read_text(encoding="utf-8"))
    text = (ROOT / "docs/accuracy/methodology.md").read_text(encoding="utf-8")
    printed = {
        name: (int(active), int(errors))
        for name, active, errors in re.findall(r"^\| \*\*([^*]+)\*\* \| (\d+) \| (\d+) \|", text, re.MULTILINE)
    }
    assert printed == {
        name: (
            sum(i["statement_type"] == key for i in doc["identities"]),
            sum(i["statement_type"] == key and i["severity"] == "error" for i in doc["identities"]),
        )
        for name, key in families.items()
    }
    assert {i["statement_type"] for i in doc["identities"]} == set(families.values())


@pytest.fixture
def failed(tmp_path: Path) -> Callable[[list[Row]], set[str]]:
    """Run the whole script on one made-up annual report and return the identities it fails."""
    duckdb = pytest.importorskip("duckdb")

    def run(rows: list[Row], fiscal_period: str = "FY") -> set[str]:
        con = duckdb.connect()
        con.execute("CREATE TABLE index_membership AS SELECT '1' AS cik, 'SP500' AS index_name")
        con.execute(
            "CREATE TABLE entity AS SELECT '1' AS cik, 'Made-up Co' AS name, 'Industrials' AS sector, '3500' AS sic_code"
        )
        con.execute(
            "CREATE TABLE filing AS SELECT 'a-1' AS accession_id, '1' AS entity_id, '10-K' AS form_type, "
            "DATE '2024-12-31' AS report_date, TIMESTAMP '2025-02-14 21:00:00' AS accepted_at, "
            "TRUE AS is_audited, NULL::VARCHAR AS superseded_by"
        )
        con.execute(
            "CREATE TABLE fact (concept VARCHAR, standard_concept VARCHAR, priority SMALLINT, "
            "numeric_value DOUBLE, data_quality VARCHAR, "
            "entity_id VARCHAR DEFAULT '1', accession_id VARCHAR DEFAULT 'a-1', unit VARCHAR DEFAULT 'USD', "
            "period_start DATE, period_end DATE DEFAULT '2024-12-31', fiscal_period VARCHAR DEFAULT 'FY', "
            "period_span_days INTEGER, is_cumulative BOOLEAN DEFAULT FALSE, derivation_type VARCHAR, "
            "accepted_at TIMESTAMP DEFAULT '2025-02-14 21:00:00', statement_type VARCHAR)"
        )
        con.executemany(
            "INSERT INTO fact (concept, standard_concept, priority, numeric_value, data_quality) "
            "VALUES (?, ?, ?, ?, ?)",
            rows,
        )
        con.execute("UPDATE fact SET fiscal_period = ?", [fiscal_period])
        con.execute("UPDATE fact SET unit = 'shares' WHERE standard_concept LIKE '%Shares%'")
        con.execute("UPDATE fact SET unit = 'USD/shares' WHERE standard_concept LIKE 'EPS%'")
        for table in ("fact", "filing", "entity", "index_membership"):
            con.execute(f"COPY {table} TO '{tmp_path / table}' (FORMAT parquet)")
        con.execute(f"SET VARIABLE valuein_bucket_base = '{tmp_path}'")
        con.execute(re.sub(r"^\.print.*$", "", SCRIPT.read_text(encoding="utf-8"), flags=re.MULTILINE))
        return {key for (key,) in con.execute("SELECT DISTINCT identity_key FROM violations").fetchall()}

    return run


@pytest.mark.parametrize(
    "row",
    [
        ("ext:MembersCapitalOfTheFund", "Other", 1, 123_457.0, "standard"),
        ("html:line:bs:equity:members-capital", "Other", 1, 123_457.0, "html_derived"),
        ("us-gaap:PreferredStockValue@9m", "Other", 0, 123_457.0, "standard"),
        ("us-gaap:PreferredStockValue", "Other", 0, 123_457.0, "filed_wrong"),
        ("us-gaap:PreferredStockValue", "Other", 0, 123_457.0, "filed_other_line"),
        ("fds5:PREFERRED", "Other", 0, 123_457.0, "ex27_wrong"),
        ("fds5:PREFERRED", "Other", 0, 123_457.0, "ex27_other_line"),
    ],
    ids=lambda row: f"{row[0]} {row[4]}",
)
def test_the_rounding_unit_is_read_from_the_rows_chosen_for_a_line(
    failed: Callable[[list[Row]], set[str]], row: Row
) -> None:
    """A figure to the dollar that stands for no line does not turn rounding in millions into a failure."""
    assert failed([*ROUNDED, row]) == set()


def test_a_line_to_the_dollar_still_sets_the_rounding_unit(failed: Callable[[list[Row]], set[str]]) -> None:
    """The slack follows the filing's own figures, tags without a standard name included, and never hides a real gap."""
    assert failed(ROUNDED) == set()
    assert failed([*ROUNDED, ("us-gaap:PreferredStockValue", "Other", 0, 123_457.0, "standard")]) == {EQ_01}
    total, *parts = ROUNDED
    assert failed([(*total[:3], 5_005e6, total[4]), *parts]) == {EQ_01}


def test_a_figure_that_stands_for_no_line_closes_no_gap(failed: Callable[[list[Row]], set[str]]) -> None:
    """The lines read by their tag are the filing's lines: land closes the property gap only when it is one."""
    assert failed([*PROPERTY, ("us-gaap:Land", "Other", 0, 50e6, "standard")]) == set()
    assert failed([*PROPERTY, ("us-gaap:Land", "Other", 0, 50e6, "filed_wrong")]) == {"bs_07_ppe_net"}


def _f(standard_concept: str, value: float, concept: str = "") -> Row:
    """The elected row of one line; a value is in millions unless the line counts shares or is per share."""
    scale = 1 if "Shares" in standard_concept or standard_concept.startswith("EPS") else 1e6
    return (concept or f"us-gaap:{standard_concept}", standard_concept, 1, value * scale, "standard")


def _line(concept: str, value: float) -> Row:
    """A filed line that no concept carries, in millions."""
    return (concept, "Other", 0, value * 1e6, "standard")


def _sheet(assets: float, liabilities: float, equity: float) -> list[Row]:
    """The three totals of a balance sheet."""
    return [_f("TotalAssets", assets), _f("TotalLiabilities", liabilities), _f("TotalEquity", equity)]


def _sum(**lines: float) -> list[Row]:
    """One elected row per standard concept."""
    return [_f(name, value) for name, value in lines.items()]


def _eps(income: float, eps: float, shares: float) -> list[Row]:
    """The three figures of the basic EPS sum; the income is in millions."""
    return [_f("NetIncomeToCommon", income), _f("EPSBasic", eps), _f("WeightedAvgSharesBasic", shares)]


def _cash(change: float) -> list[Row]:
    """A cash-flow statement whose three activities add up to 300 million."""
    return _sum(NetChangeInCash=change, OperatingCashFlow=500, InvestingCashFlow=-300, FinancingCashFlow=100)


#: (case, rule, a filing that fails it, a filing that passes it).
CASES: list[tuple[str, str, list[Row], list[Row]]] = [
    ("a gap of any size", "bs_01_accounting_equation", _sheet(1000, 400, 300), _sheet(1000, 400, 600)),
    (
        "up to 0.5% of assets is a small gap",
        "bs_01_accounting_equation",
        _sheet(10_000, 6_000, 3_900),
        _sheet(10_000, 6_000, 3_960),
    ),
    (
        "the company's own line",
        "bs_01_accounting_equation",
        _sheet(1000, 400, 500),
        [*_sheet(1000, 400, 500), _line("html:line:bs:mezzanine:preferred-units", 100)],
    ),
    (
        "published temporary equity is a term",
        "bs_01_accounting_equation",
        [*_sheet(1000, 400, 600), _f("TemporaryEquity", 100)],
        [*_sheet(1000, 400, 500), _f("TemporaryEquity", 100)],
    ),
    (
        "no size bound",
        "bs_02_assets_partition",
        _sum(TotalAssets=1000, CurrentAssets=400, TotalNoncurrentAssets=500),
        _sum(TotalAssets=1000, CurrentAssets=400, TotalNoncurrentAssets=599),
    ),
    (
        "no size bound",
        "bs_03_liabilities_partition",
        _sum(TotalLiabilities=1000, TotalCurrentLiabilities=400, TotalNoncurrentLiabilities=50),
        _sum(TotalLiabilities=1000, TotalCurrentLiabilities=400, TotalNoncurrentLiabilities=600),
    ),
    (
        "no size bound",
        "bs_04_liab_and_equity_eq_assets",
        _sum(TotalAssets=1000, TotalLiabilitiesAndEquity=1200),
        _sum(TotalAssets=1000, TotalLiabilitiesAndEquity=1001),
    ),
    (
        "no size bound, and an own line",
        "bs_07_ppe_net",
        _sum(PPENet=900, PPEGross=1000, AccumulatedDepreciation=400),
        [
            *_sum(PPENet=900, PPEGross=1000, AccumulatedDepreciation=400),
            _line("html:line:bs:assets:nuclear-fuel", 300),
        ],
    ),
    (
        "the printed lines between gross and net",
        "bs_07_ppe_net",
        _sum(PPENet=900, PPEGross=1000, AccumulatedDepreciation=400),
        [*_sum(PPENet=900, PPEGross=1000, AccumulatedDepreciation=400), _line("bridge:PropertyStatedNet", 300)],
    ),
    (
        "a part above its total",
        "bs_10_part_within_total",
        _sum(TotalLiabilities=46, TotalCurrentLiabilities=6032),
        _sum(TotalLiabilities=6032, TotalCurrentLiabilities=46),
    ),
    (
        "the company's own line",
        "is_01_gross_profit",
        _sum(TotalRevenue=1000, CostOfRevenue=600, GrossProfit=300),
        [
            *_sum(TotalRevenue=1000, CostOfRevenue=600, GrossProfit=300),
            _line("html:line:is:costs:restructuring-cost-of-sales", 100),
        ],
    ),
    (
        "a larger revenue line never clears it",
        "is_01_gross_profit",
        [
            *_sum(TotalRevenue=1000, CostOfRevenue=600, GrossProfit=500),
            ("us-gaap:Revenues", "TotalRevenue", 0, 1100e6, "standard"),
        ],
        [
            *_sum(TotalRevenue=1000, CostOfRevenue=600, GrossProfit=300),
            ("us-gaap:Revenues", "TotalRevenue", 0, 900e6, "standard"),
        ],
    ),
    (
        "no size bound",
        "is_04_continuing_ops",
        _sum(PretaxIncome=1000, IncomeTaxExpense=200, IncomeContinuingOps=500),
        [
            *_sum(PretaxIncome=1000, IncomeTaxExpense=200, IncomeContinuingOps=500),
            _line("html:line:is:below-tax:minority-interest", -300),
        ],
    ),
    (
        "two or more printed lines",
        "is_04_continuing_ops",
        [
            *_sum(PretaxIncome=1000, IncomeTaxExpense=200, IncomeContinuingOps=500),
            _line("html:line:is:below-tax:minority-interest", -100),
        ],
        [
            *_sum(PretaxIncome=1000, IncomeTaxExpense=200, IncomeContinuingOps=500),
            _line("html:line:is:below-tax:minority-interest", -100),
            _line("html:line:is:below-tax:trust-distributions", -200),
        ],
    ),
    (
        "no size bound",
        "is_10_comprehensive_income",
        _sum(ComprehensiveIncome=1000, NetIncome=500, OtherComprehensiveIncome=100),
        _sum(ComprehensiveIncome=1000, NetIncome=950, NetIncomeToCommon=900, OtherComprehensiveIncome=100),
    ),
    (
        "no size bound",
        "is_11_comprehensive_income_consolidated",
        _sum(
            ComprehensiveIncomeIncludingNCI=1000,
            NetIncomeIncludingNCI=500,
            OtherComprehensiveIncomeIncludingNCI=100,
        ),
        _sum(
            ComprehensiveIncomeIncludingNCI=1000,
            NetIncomeIncludingNCI=900,
            OtherComprehensiveIncomeIncludingNCI=100,
        ),
    ),
    (
        "the minority's share with the wrong sign",
        "is_12_minority_share_sign",
        _sum(NetIncomeIncludingNCI=890, NetIncome=941, NetIncomeNCI=51),
        _sum(NetIncomeIncludingNCI=992, NetIncome=941, NetIncomeNCI=51),
    ),
    (
        "the minority's share with the wrong sign",
        "is_13_minority_comprehensive_sign",
        _sum(ComprehensiveIncomeIncludingNCI=30_536, ComprehensiveIncome=30_087, ComprehensiveIncomeNCI=-449),
        _sum(ComprehensiveIncomeIncludingNCI=30_536, ComprehensiveIncome=30_087, ComprehensiveIncomeNCI=449),
    ),
    (
        "no size bound, and the numerator the EPS note prints",
        "eps_01_basic_eps_consistency",
        _eps(1000, 2.0, 400e6),
        [*_eps(1000, 2.0, 400e6), _line("bridge:NetIncomeAllocatedToCommon", 800)],
    ),
    (
        "half a cent a share is rounding, more than the small gap is not",
        "eps_01_basic_eps_consistency",
        _eps(1000, 2.45, 400e6),
        _eps(1000, 2.51, 400e6),
    ),
    (
        "a count without its scale",
        "eps_04_share_count_scale",
        [_f("WeightedAvgSharesBasic", 189_601_000), _f("CommonSharesOutstanding", 189_847)],
        [_f("WeightedAvgSharesBasic", 189_601_000), _f("CommonSharesOutstanding", 189_847_000)],
    ),
    (
        "a basic count to the share beside a diluted one in thousands",
        "eps_03_diluted_shares_ge_basic",
        [_f("WeightedAvgSharesBasic", 27_749_037), _f("WeightedAvgSharesDiluted", 27_748_000)],
        [_f("WeightedAvgSharesBasic", 27_748_037), _f("WeightedAvgSharesDiluted", 27_748_000)],
    ),
    ("the sum of the statement", "cf_01_big_five", _cash(500), _cash(300)),
    ("the exchange-rate line", "cf_01_big_five", _cash(350), [*_cash(350), _f("FXEffectOnCash", 50)]),
    (
        "the company's own line",
        "cf_01_big_five",
        _cash(350),
        [*_cash(350), _line("html:line:cf:other:cash-held-for-sale", 50)],
    ),
    (
        "a third class of equity",
        "eq_01_total_parent_nci",
        _sum(TotalEquity=25_050, ParentEquity=23_595, NoncontrollingInterest=1_262),
        _sum(TotalEquity=25_050, ParentEquity=23_595, NoncontrollingInterest=1_262, PreferredEquity=193),
    ),
    (
        "a printed equity line no concept carries",
        "eq_01_total_parent_nci",
        _sum(TotalEquity=25_050, ParentEquity=23_595, NoncontrollingInterest=1_262),
        [
            *_sum(TotalEquity=25_050, ParentEquity=23_595, NoncontrollingInterest=1_262),
            _line("us-gaap:DeferredCompensationEquity", 193),
        ],
    ),
    (
        "preferred printed outside the shareholders' equity",
        "eq_02_parent_common_preferred",
        _sum(ParentEquity=1000, CommonEquity=900, PreferredEquity=200),
        _sum(ParentEquity=900, CommonEquity=900, PreferredEquity=200, TotalEquity=900),
    ),
]


@pytest.mark.parametrize(
    ("rule", "wrong", "right"), [case[1:] for case in CASES], ids=[f"{case[1]} {case[0]}" for case in CASES]
)
def test_a_rule_fails_and_passes_as_published(
    failed: Callable[..., set[str]], rule: str, wrong: list[Row], right: list[Row]
) -> None:
    """One made-up filing that breaks the rule and one that meets it, as its description says."""
    assert rule in failed(wrong)
    assert rule not in failed(right)


def test_the_fiscal_period_labels_are_the_published_ones(failed: Callable[..., set[str]]) -> None:
    """Half years and nine months are labels; a transition period is one only on a transition report."""
    rows = [_f("TotalAssets", 1000)]
    for label in ("H1", "H2", "M9"):
        assert failed(rows, label) == set(), label
    for label in ("T1", "H3"):
        assert failed(rows, label) == {"ps_03_fiscal_period_valid"}, label


def test_the_workflow_installs_duckdb() -> None:
    """Without DuckDB the tests above are skipped, so the workflow that runs them must bring it."""
    text = (ROOT / ".github/workflows/doc-integrity.yml").read_text(encoding="utf-8")
    assert re.search(r"--with 'duckdb[^']*'.* pytest tests", text)
