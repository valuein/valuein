"""The gate for public texts: it stops a text that says how the data is produced, and only that."""

from __future__ import annotations

import json
import re
import subprocess
from pathlib import Path

import pytest
import public_text_gate as gate

ROOT = Path(__file__).resolve().parent.parent

#: (rule, a made-up text that breaks it). Every rule needs at least one.
EVERYWHERE_CASES = [
    ("score weight", "Docked for a failed check (-0.40)."),
    ("score weight", "Net buying, weighted by rank (first 9, second 8)."),
    ("score formula", "The confidence is agreement × audit status × age decay."),
    ("evidence order", "Chosen by precedence order."),
    ("evidence order", "Taken from the strongest evidence."),
    ("evidence order", "Tags are mapped with a waterfall approach."),
    ("corpus cut-off", "A tag with < 7 000 facts is left alone."),
    ("corpus cut-off", "Tags used by at least 70 distinct filers."),
    ("vague source", "Closes from free public sources: the exchange."),
    ("machine path", "Run it in /home/jane/repo."),
    ("machine path", "See ~/SomeProjects/repo."),
    ("private repository path", "Generated from `some-repo:scripts/build.py`."),
    ("private repository link", "https://github.com/valuein/some-repo"),
]
DATA_TEXT_CASES = [
    ("percentage", "A gap up to 7% is ignored."),
    ("count out of a sample", "Right on 71 of 75 rows."),
    ("weight", "Minus 0.4 when a check fails."),
    ("threshold", "Kept when at least 7 holders report it."),
    ("industry code range", "Not computed for SIC 1000-1999."),
    ("file or hash name", "Set in configs/rules.yaml."),
    ("other vendor", "Buildings at cost; Compustat ABCD."),
    ("tag choice", "The newer tag ranks before the older one."),
    ("filing used as an example of a rule", "Only closes with it (Made-up Co 0000000001-19-000013)."),
]


@pytest.mark.parametrize(("rule", "text"), EVERYWHERE_CASES)
def test_a_recipe_is_caught_in_any_file(rule: str, text: str) -> None:
    """The text breaks its rule, and ``cut`` leaves nothing that does."""
    assert rule in {f.rule for f in gate.findings(text)}
    assert gate.findings(gate.cut(text)) == []


@pytest.mark.parametrize(("rule", "text"), DATA_TEXT_CASES)
def test_a_recipe_is_caught_in_a_data_text(rule: str, text: str) -> None:
    """The stricter rules apply to the data texts only."""
    assert rule in {f.rule for f in gate.findings(text, data_text=True)}
    assert gate.findings(text) == []
    assert gate.findings(gate.cut(text, data_text=True), data_text=True) == []


def test_every_rule_has_a_case() -> None:
    """A rule without an example can stop matching without anyone noticing."""
    assert {rule for rule, _ in EVERYWHERE_CASES} == set(gate.EVERYWHERE)
    assert {rule for rule, _ in DATA_TEXT_CASES} == set(gate.DATA_TEXTS)


def test_an_internal_name_is_caught_and_never_listed(monkeypatch: pytest.MonkeyPatch) -> None:
    """The gate knows internal names by hash, whatever the case, so this repo does not list them."""
    monkeypatch.setattr(gate, "INTERNAL_NAME_HASHES", frozenset({gate.name_hash("made_up_table")}))
    assert [f.rule for f in gate.findings("Read from MADE_UP_TABLE.")] == ["internal name"]
    assert gate.findings("Read from another_made_up_table.") == []
    assert all(re.fullmatch(r"[0-9a-f]{12}", h) for h in gate.INTERNAL_NAME_HASHES)


@pytest.mark.parametrize(
    "text",
    [
        "ROE = net margin × asset turnover × equity multiplier",
        "Uploads run in /home/runner/work.",
        "Shares held, up to 25 names per call.",
        "https://github.com/valuein/valuein/issues",
        "Filter confidence_score >= 0.95 for the cleanest rows.",
        "io.github.valuein:mcp",
    ],
)
def test_ordinary_texts_pass(text: str) -> None:
    """What the data means and how to use it is never a finding."""
    assert gate.findings(text) == []


def test_cut_keeps_what_the_reader_needs() -> None:
    """The smallest part goes: a phrase, then a bracket, then a sentence. A clean text is returned as it is."""
    clean = "Two  spaces stay.\nSo does a line break."
    assert gate.cut(clean) == clean
    assert gate.cut("Docked for a failed check (-0.40), a revision (-0.20).") == "Docked for a failed check, a revision."
    assert gate.cut("Closes from free public sources: the exchange.") == "Closes from the exchange."
    assert (
        gate.cut("Interest cost. The newer tag ranks before the older one. In USD.", data_text=True)
        == "Interest cost. In USD."
    )
    assert gate.cut("Sales at cost; Compustat ABCD. In USD.", data_text=True) == "Sales at cost. In USD."


def test_every_allowed_phrase_is_still_in_use() -> None:
    """An exception that no data text needs any more is deleted."""
    texts = "".join((ROOT / rel).read_text(encoding="utf-8") for rel in gate.DATA_TEXT_FILES)
    texts = " ".join(re.sub(r"\\n", " ", texts).split())
    assert [phrase for phrase in gate.ALLOWED if phrase not in texts] == []


def test_the_catalog_carries_no_other_vendors_code_or_reviewer() -> None:
    """The catalog's rows hold our own fields only."""
    concepts = json.loads((ROOT / "docs/data_catalog.json").read_text(encoding="utf-8"))["concepts"]
    keys = {key for concept in concepts for key in concept}
    assert keys == {
        "name", "statement", "category", "unit", "level", "is_flow", "definition",
        "gaap_ifrs_comparable", "reviewed", "review_confidence",
    }


def test_the_catalog_generator_cleans_what_the_manifest_says() -> None:
    """A definition with a recipe in it is printed without it, and a corrected one wins over our own words."""
    catalog = pytest.importorskip("generate_catalog")
    raw = {"standard_concept": "MadeUp", "definition": "Land at cost; Compustat ABCD.", "reviewed_by": "Jane"}
    (row,) = catalog.normalise_concepts([raw])
    assert row["definition"] == "Land at cost."
    assert "Jane" not in json.dumps(row)
    name, (_, ours) = next(iter(catalog.REWORDED.items()))
    assert catalog.clean_definition(name, "A corrected text.") == "A corrected text."
    assert gate.findings(ours, data_text=True) == []


def test_the_workbook_is_read() -> None:
    """The scan reads the words of the workbook, not only its file name."""
    text = gate.workbook_text(ROOT / gate.WORKBOOK)
    assert "TotalRevenue" in text and "Free sample (no token)" in text


def test_the_repository_passes() -> None:
    """No tracked file says how the data is produced."""
    if subprocess.run(["git", "rev-parse"], cwd=ROOT, capture_output=True, check=False).returncode:
        pytest.skip("not a git checkout")
    assert [f"{rel}: {hit.rule}: {hit.excerpt}" for rel, hit in gate.scan(ROOT)] == []


def test_ci_runs_the_gate() -> None:
    """The workflow runs the script on every push and pull request."""
    workflow = (ROOT / ".github/workflows/doc-integrity.yml").read_text(encoding="utf-8")
    assert "run: python3 scripts/public_text_gate.py" in workflow
    assert "--with openpyxl" in workflow, "without it the catalog generator's test is skipped"
