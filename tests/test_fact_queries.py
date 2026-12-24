"""The SQL samples in the public docs read one figure per line, period and filing.

A filing can tag one line twice, and an annual report repeats earlier years, so ``fact`` holds
several rows for one ``standard_concept``. A sample that does not say which row it wants
returns whichever comes first. ``fact.priority`` marks the chosen one (``docs/schema.json``).
"""

from __future__ import annotations

import json
import re
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
DOCS = ("README.md", "AGENTS.md", *(f"docs/{p.name}" for p in sorted((ROOT / "docs").glob("*.md"))))

_FENCE = re.compile(r"^```(?:sql|python)\n(.*?)^```", re.DOTALL | re.MULTILINE)
_READS_FACT = re.compile(r"\b(?:FROM|JOIN)\s+fact\b")
_NAMES = re.compile(r"standard_concept\s*(?:=\s*('\w+')|IN\s*\(([^)]*)\))")

#: Samples that read every row on purpose, by a line only they hold, and why.
ALL_ROWS = {
    "fa.concept          AS raw_xbrl_tag": "it lists every raw tag behind one name",
    'SELECT * FROM fact"': "it shows the shape of the table, not a figure",
    "SELECT fact_id, entity_id": "any one row serves to recompute its id",
    "max(accepted_at) AS latest": "it reads the newest acceptance time, not a figure",
}


def _samples() -> list[tuple[str, str]]:
    """Every code block that reads ``fact``, with the file it stands in."""
    return [
        (rel, block)
        for rel in DOCS
        for block in _FENCE.findall((ROOT / rel).read_text(encoding="utf-8"))
        if _READS_FACT.search(block)
    ]


SAMPLES = _samples()
_IDS = [f"{rel}:{n}" for n, (rel, _) in enumerate(SAMPLES)]


def test_the_samples_are_found() -> None:
    """The README has one, the cookbook more than ten."""
    files = [rel for rel, _ in SAMPLES]
    assert files.count("README.md") >= 1
    assert files.count("docs/QUERY_COOKBOOK.md") > 10


@pytest.mark.parametrize(("rel", "block"), SAMPLES, ids=_IDS)
def test_a_sample_says_which_row_of_a_line_it_reads(rel: str, block: str) -> None:
    """Each read of ``fact`` filters ``priority = 1`` or ranks by it."""
    if any(mark in block for mark in ALL_ROWS):
        return
    reads = len(_READS_FACT.findall(block))
    says = len(re.findall(r"\bpriority\s*=\s*1\b|\bpriority DESC\b", block))
    assert says >= reads, f"{rel}: a read of `fact` that leaves the choice between tags open"


@pytest.mark.parametrize(("rel", "block"), SAMPLES, ids=_IDS)
def test_a_sample_names_lines_that_exist(rel: str, block: str) -> None:
    """Every ``standard_concept`` of a sample is in the published catalog."""
    catalog = json.loads((ROOT / "docs" / "data_catalog.json").read_text(encoding="utf-8"))
    known = {concept["name"] for concept in catalog["concepts"]}
    used = {n for m in _NAMES.findall(block) for n in re.findall(r"'(\w+)'", " ".join(m))}
    assert used <= known, f"{rel}: {sorted(used - known)} has no rows"


@pytest.mark.parametrize(("rel", "block"), SAMPLES, ids=_IDS)
def test_a_pivot_never_mixes_the_years_of_one_filing(rel: str, block: str) -> None:
    """``MAX(CASE ...)`` over a whole filing returns its best year, not its latest."""
    for keys in re.findall(r"GROUP\s+BY\s+([^\n]*accession_id[^\n]*)", block):
        assert re.search(r"period_end|fiscal_year", keys), f"{rel}: GROUP BY {keys}"


def test_a_list_of_index_members_has_one_row_per_company() -> None:
    """``references`` has a row per security: JPMorgan's preferred shares made it nine rows."""
    found = 0
    for rel in DOCS:
        for block in _FENCE.findall((ROOT / rel).read_text(encoding="utf-8")):
            if re.search(r"JOIN\s+index_membership", block) and "is_active" in block:
                found += 1
                assert "is_primary_ticker" in block, f"{rel}: several rows for one company"
    assert found >= 4


#: Names the equity concepts had before they were renamed; ``fact`` holds no row under them.
RETIRED_NAMES = re.compile(
    r"\b(StockholdersEquity|StockholdersEquityIncludingNCI|MinorityInterest|PreferredStockValue)\b"
)


def test_examples_ask_for_no_retired_concept_name() -> None:
    """A retired name returns an empty row, not an error, so the example code must not use one."""
    found = []
    for path in sorted((ROOT / "examples").rglob("*.ipynb")):
        cells = json.loads(path.read_text(encoding="utf-8"))["cells"]
        found += [path.name for cell in cells if RETIRED_NAMES.search("".join(cell["source"]))]
    for path in sorted((ROOT / "examples").rglob("*.py")):
        found += [path.name] if RETIRED_NAMES.search(path.read_text(encoding="utf-8")) else []
    assert found == []
