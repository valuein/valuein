"""Public prose must agree with the machine-readable sources it quotes."""

from __future__ import annotations

import json
import re
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent


def _read(rel: str) -> str:
    """Return the text of a repo file."""
    return (ROOT / rel).read_text(encoding="utf-8")


def test_methodology_table_matches_baseline() -> None:
    """The methodology headline table quotes baseline.json's figures exactly."""
    base = json.loads(_read("docs/accuracy/baseline.json"))["standardized_facts"]
    text = _read("docs/accuracy/methodology.md")
    modern = base["by_era"]["modern_2010_onward"]
    for expected in (
        f"{base['overall']['accuracy_pct']:.2f} %",
        f"{modern['accuracy_pct']:.2f} %",
        f"{base['overall']['filings']:,}",
        f"{modern['filings']:,}",
    ):
        assert expected in text, expected


#: A figure quoted from baseline.json: `<!-- accuracy:<json.path>:<format> -->VALUE<!-- /accuracy -->`.
#: data-pipeline's publish-accuracy-baseline.yml re-renders VALUE (scripts/render_accuracy_prose.py)
#: in the same commit that refreshes baseline.json, so a refresh never leaves the prose behind.
ACCURACY_MARKER = re.compile(
    r"<!-- accuracy:(?P<path>[A-Za-z0-9_.]+):(?P<fmt>[a-z]+) -->(?P<value>[^<\n]*)<!-- /accuracy -->"
)
ACCURACY_FORMATS = {
    "pct": lambda v: f"{v:.2f} %",
    "count": lambda v: f"{v:,}",
    "millions": lambda v: f"{v / 1_000_000:.1f} M",
    "date": lambda v: v[:10],
}


@pytest.mark.parametrize("rel", ["docs/accuracy/methodology.md", "docs/accuracy/README.md"])
def test_quoted_accuracy_figures_match_baseline(rel: str) -> None:
    """Every marked figure equals baseline.json, and every marker is well formed."""
    base = json.loads(_read("docs/accuracy/baseline.json"))
    text = _read(rel)
    markers = list(ACCURACY_MARKER.finditer(text))
    assert markers, f"{rel} quotes no figure between accuracy markers"
    assert text.count("<!-- accuracy:") == text.count("<!-- /accuracy -->") == len(markers), rel
    for m in markers:
        node = base
        for key in m["path"].split("."):
            node = node[key]
        assert m["value"] == ACCURACY_FORMATS[m["fmt"]](node), (rel, m["path"])


def test_accuracy_pages_do_not_claim_perfect_accuracy() -> None:
    """No accuracy page may state a 100 % headline while the baseline is below it."""
    base = json.loads(_read("docs/accuracy/baseline.json"))["standardized_facts"]
    assert base["overall"]["accuracy_pct"] < 100
    for rel in ("docs/accuracy/README.md", "docs/accuracy/methodology.md", "README.md"):
        assert "**100 %**" not in _read(rel), rel
        assert "0 identity failures" not in _read(rel), rel


def test_readme_data_model_names_every_public_table() -> None:
    """Every table in the public schema appears in the README data model."""
    tables = json.loads(_read("docs/schema.json"))["tables"]
    readme = _read("README.md")
    missing = [name for name in tables if f"`{name}`" not in readme]
    assert not missing, missing


#: Docs that carry the SEC-sourcing claim.
SOURCING_DOCS = ("docs/COMPLIANCE_AND_DDQ.md", "docs/METHODOLOGY.md")


def test_sourcing_claims_are_scoped_to_sec_filings() -> None:
    """DDQ and methodology state the SEC-sourcing claim and never inflate it to "100%".

    Share-class identifiers (OpenFIGI) and logos are not SEC data, so the docs scope the claim.
    """
    for rel in SOURCING_DOCS:
        text = _read(rel)
        assert "100% of the data originates" not in text, rel
        assert "All financial statements, ownership and insider data come from SEC filings" in text, rel


#: DDQ sentences the code and the Terms contradict (2026-10-29 accuracy review).
DDQ_RETIRED_CLAIMS = (
    "No web scraping",  # the pipeline downloads SEC filings and the OpenFIGI mapping programmatically
    "| **PII** | Not present",  # accounts hold emails and names; filings name insiders
    "99.9%",  # plans.ts: self-serve plans carry no SLA or uptime commitment
    "24/7",  # Institutional support is a 4-hour business-hours target, not an SLA
    "zero-retention tier",  # no zero-data-retention arrangement with any provider
    "Read-only Bearer tokens",  # the same token also writes Workspace state through the MCP
    "millisecond-resolution",  # EDGAR's acceptance time is to the second at best
    "Historical snapshots are never overwritten",  # patch/incremental exports rewrite the live snapshot
    "SLA.md",  # the SLA was retired; service levels live only in an Enterprise Agreement
)


def test_ddq_carries_no_retired_claims() -> None:
    """The DDQ repeats none of the claims the 2026-10-29 review found false."""
    text = _read("docs/COMPLIANCE_AND_DDQ.md")
    found = [claim for claim in DDQ_RETIRED_CLAIMS if claim in text]
    assert not found, found


#: The approved membership sentence (founder, 2026-12-03): index membership is built from SEC filings only.
SEC_ONLY_MEMBERSHIP = (
    "Index membership is reconstructed independently by Valuein from SEC filings only (index funds' N-PORT, N-CSR, "
    "N-30D and N-Q schedules; issuers' own filings such as 8-Ks, 10-Ks, 10-Qs, Form 25 / 15 and 8-K12B / "
    "8-K12G3); never from an index provider's licensed constituent data."
)

#: Wording of the retired builds: a public constituent list, news-dated changes, the fund-website Russell panel.
RETIRED_MEMBERSHIP_WORDING = (
    "constituent lists",
    "reports of index changes",
    "fund_holdings",
    "public_constituent_list",
    "historical_seed",
    "public_list",
    "fund-holdings observation",
    "holdings panel",
    "Russell panel",
    "2016-12-30",
    "2000-09-30",
    # The issuer list before the 2026-12-04 correction (the build also reads 10-Ks and 10-Qs); "curated lists" gloss.
    "issuers' 8-Ks",
    "curated lists",
)

MEMBERSHIP_DOCS = ("README.md", "CLAUDE.md", "docs/COMPLIANCE_AND_DDQ.md", "docs/schema.json")


def test_ddq_membership_answer_is_scoped() -> None:
    """The membership answer says SEC filings only, never names a website, a fund firm or a provider check, and
    never calls membership exact or 1993-deep (founder, 2026-10-29; SEC filings only, founder 2026-12-03)."""
    text = _read("docs/COMPLIANCE_AND_DDQ.md")
    section = text.split("- **Index membership:**", 1)[1].split("- **Transformations:**", 1)[0]
    assert SEC_ONLY_MEMBERSHIP in section
    assert "does not fetch data from any index provider's website" in section
    for banned in ("exact", "1993", "scrape-free", "public sources", "public information"):
        assert banned not in section, banned
    assert not re.search(r"https?://|www\.|\b[\w-]+\.(org|com|net|io)\b", section), "the answer names a website"


@pytest.mark.parametrize("rel", MEMBERSHIP_DOCS)
def test_membership_docs_carry_no_retired_sourcing_wording(rel: str) -> None:
    """No public doc still says membership comes from a public list, public reports or a fund-website panel.

    Founder decision 2026-12-03: index membership is built from SEC filings only (``source`` is one of
    fund_filings, event_filing, rule_calendar, succession_config, segment_identity).
    """
    text = _read(rel)
    found = [w for w in RETIRED_MEMBERSHIP_WORDING if w.lower() in text.lower()]
    assert not found, (rel, found)


def test_readme_membership_row_states_the_sec_only_coverage() -> None:
    """The README index_membership row names the SEC-only sources and the measured Russell start days."""
    row = next(ln for ln in _read("README.md").splitlines() if ln.startswith("| `index_membership` |"))
    assert "SEC filings only" in row
    assert "RUSSELL1000" in row and "2000-10-02" in row and "2001-04-02" in row
    assert "effective_known_on" in row and "removal_known_on" in row


@pytest.mark.parametrize("rel", ["README.md", "docs/schema.json"])
def test_the_russell_grading_is_not_published(rel: str) -> None:
    """How the Russell rows are graded against an index provider's own lists stays internal (founder, 2026-10-29)."""
    assert "reconstitution list" not in _read(rel).lower()


LICENCE_DOCS = (
    "README.md",
    "SUPPORT.md",
    "AGENTS.md",
    "docs/MCP_TOOLS.md",
    "docs/WORKSPACE_GUIDE.md",
    ".github/ISSUE_TEMPLATE/config.yml",
)
RETIRED_LICENCE_NAMES = re.compile(
    r"commercial licen[cs]e|commercial agreement|enterprise-only", re.IGNORECASE
)


def test_institutional_tier_is_not_sold_with_redistribution_rights() -> None:
    """plans.ts sets redistribution=false on every plan: redistribution is a Redistribution Licence.

    Founder decision 2026-10-28: no plan includes redistribution, resale or white-label,
    Enterprise included; data vendors sign a separate Redistribution Licence.
    """
    for rel in LICENCE_DOCS:
        text = re.sub(
            r"<!-- GEN:.*?<!-- /GEN:[^>]*-->", "", _read(rel), flags=re.DOTALL | re.IGNORECASE
        )
        assert "commercial redistribution" not in text.lower(), rel
        assert "redistribution license" not in text.lower(), rel
        assert "expanded redistribution" not in text.lower(), rel
        assert "commercial licen" not in text.lower(), rel


def test_retired_licence_names_are_gone() -> None:
    """The retired names ("Commercial licence", "Enterprise-only") are gone, GEN blocks included.

    Founder decision 2026-10-28.
    """
    for rel in LICENCE_DOCS:
        match = RETIRED_LICENCE_NAMES.search(_read(rel))
        assert match is None, f"{rel}: {match.group(0) if match else ''}"


def test_enterprise_rows_name_the_redistribution_licence_as_separate() -> None:
    """Enterprise is the team tier; redistribution is a separate licence no plan includes."""
    readme = _read("README.md")
    enterprise = next(ln for ln in readme.splitlines() if ln.startswith("| **Enterprise** |"))
    assert "Enterprise Agreement" in enterprise
    assert "redistribution" not in enterprise.lower()
    assert "separate **Redistribution Licence**" in readme
    tools = _read("docs/MCP_TOOLS.md")
    row = next(ln for ln in tools.splitlines() if ln.startswith("| Enterprise |"))
    assert "redistribution, resale and white-label: separate Redistribution Licence" in row
    guide = _read("docs/WORKSPACE_GUIDE.md")
    label = "| **Redistribution · resale · white-label** |"
    row = next(ln for ln in guide.splitlines() if ln.startswith(label))
    assert row.rstrip(" |").endswith("— (separate Redistribution Licence)")


ENTERPRISE_RETIRED_CLAIMS = (
    "dedicated infra",  # no dedicated infrastructure is delivered or contracted
    "zero-retention option",  # no Enterprise zero-data-retention arrangement (BYO-key strict mode is separate)
    "sub-minute",  # Enterprise freshness equals Institutional
    "bespoke SLA",  # service levels live in the Order Form
    "multi-seat",  # Enterprise is a firm licence with analyst seats, not per-seat multi-seat
)


def test_enterprise_promises_match_the_firm_licence() -> None:
    """Founder decision 2026-11-22: Enterprise is a firm licence (analyst seats included, agents unlimited).

    Public docs must not promise what the Order Form does not deliver.
    """
    for rel in (*LICENCE_DOCS, "docs/METHODOLOGY.md"):
        text = _read(rel).lower()
        found = [claim for claim in ENTERPRISE_RETIRED_CLAIMS if claim.lower() in text]
        assert not found, f"{rel}: {found}"


def test_generated_mcp_summary_matches_plans() -> None:
    """The README's generated MCP summary sells no redistribution and names no stale universe count.

    plans.ts sets redistribution=false on every tier, and the old "19,000+" universe figure
    predates the full-universe build. Rendering the template (not the README) catches the
    generator itself, so the next manifest sync cannot bring either claim back.
    """
    import sync_mcp_manifest as sync

    rendered = sync.render_summary(
        {"counts": {"tools_live": 1, "tools_stub": 0, "tools": 1, "prompts": 1, "resources": 1}},
        json.loads((Path(__file__).parent / "fixtures" / "figures.json").read_text()),
    )
    assert "redistribution license" not in rendered
    assert RETIRED_LICENCE_NAMES.search(rendered) is None
    assert "single-seat internal use" in rendered
    assert "separate Redistribution Licence, which no plan includes" in rendered
    assert "19,000" not in rendered
    assert "Benchmark (every S&P 500 member" in rendered


def test_no_stale_universe_count_or_form_scope() -> None:
    """Public docs carry neither the stale 19,000+ universe count nor the pre-2026-09-22 6-K exclusion."""
    for rel in (
        "docs/METHODOLOGY.md",
        "docs/COMPLIANCE_AND_DDQ.md",
        "docs/accuracy/README.md",
        "docs/accuracy/methodology.md",
    ):
        assert "19,000" not in _read(rel), rel
    assert "6-K (FPI interims) is not currently in the ingest scope" not in _read("docs/METHODOLOGY.md")


def test_raw_tag_count_agrees_across_docs() -> None:
    """The catalog generator and the methodology quote the same raw-tag count (taxonomy_guide: 11,966)."""
    assert "15,000+" not in _read("scripts/generate_catalog.py")
    assert "15,000+" not in _read("docs/data_catalog.md")
    figures = json.loads((Path(__file__).parent / "fixtures" / "figures.json").read_text())
    tags = figures["dataset"]["tableCounts"]["taxonomy_guide"]
    concepts = figures["dataset"]["conceptCount"]
    for rel in ("docs/METHODOLOGY.md", "docs/COMPLIANCE_AND_DDQ.md"):
        text = _read(rel)
        assert f"<!-- GEN:taxonomy-tags -->{tags}<!-- /GEN:taxonomy-tags -->" in text, rel
        assert f"<!-- GEN:taxonomy-concepts -->{concepts}<!-- /GEN:taxonomy-concepts -->" in text, rel


def test_sql_blocks_do_not_name_a_cte_with_a_duckdb_keyword() -> None:
    """`asof` is a DuckDB join keyword: `FROM asof JOIN ...` is a parser error for readers."""
    pattern = re.compile(r"\b(?:WITH|FROM|JOIN)\s+asof\b", re.IGNORECASE)
    for rel in ("README.md", "AGENTS.md", "docs/QUERY_COOKBOOK.md", "docs/METHODOLOGY.md", "docs/SDK_USE_CASES.md"):
        assert not pattern.search(_read(rel)), rel


def test_duckdb_dot_commands_are_separate_c_arguments() -> None:
    """The DuckDB CLI rejects `.read` after a `;` inside one -c string (parser error)."""
    bad = re.compile(r";\s*\.read\b")
    for rel in ("README.md", "docs/accuracy/README.md", "docs/accuracy/methodology.md", "scripts/accuracy/accuracy_check.sql"):
        assert not bad.search(_read(rel)), rel
    assert "sample/$t.parquet" not in _read("docs/accuracy/methodology.md")


#: Membership claims the measured history contradicts (fewer members before ~2007, under half high confidence).
MEMBERSHIP_RETIRED_CLAIMS = {
    "README.md": "SP500 is survivorship-free back to 1996",
    "docs/WORKSPACE_GUIDE.md": "exact index/sector membership",
    "examples/notebooks/03_survivorship_free_screening.ipynb": "exactly as it stood",
}


@pytest.mark.parametrize(("rel", "claim"), sorted(MEMBERSHIP_RETIRED_CLAIMS.items()))
def test_membership_copy_is_not_exact(rel: str, claim: str) -> None:
    """No public doc calls the reconstructed membership history exact or wholly high confidence."""
    assert claim not in _read(rel), rel


def test_ddq_service_levels_and_sources() -> None:
    """The DDQ offers no uptime SLA, states one-business-day support and names its non-SEC sources."""
    text = _read("docs/COMPLIANCE_AND_DDQ.md")
    assert "No uptime SLA is offered" in text
    assert "more than 3 days in a row" in text
    assert "4-hour response target in business hours" in text
    assert "OpenFIGI" in text
