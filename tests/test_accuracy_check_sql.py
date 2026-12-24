"""The public accuracy script tests the rules the published figure was graded against.

``scripts/accuracy/accuracy_check.sql`` is how a customer re-derives the accuracy figure. A
concept name without rows makes an identity pass on nothing, and a missing identity or a wider
tolerance raises the figure, both without an error message. These checks are static: they read
the script, ``docs/data_catalog.json`` and ``docs/accuracy/identities.json``.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts/accuracy/accuracy_check.sql"

#: Columns that read every tag of a line on purpose: sp_11 asks for the largest revenue tag.
ALL_TAGS = {"revenue_max"}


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
