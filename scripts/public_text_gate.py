#!/usr/bin/env python3
"""Fail when a public text says how the data is produced instead of what it means.

This repository is public. Its texts say what a table, column, concept or tool
holds, how to use it, its units and joins, and the gaps a user has to know. They
leave out how a value is matched, dated, scored or repaired, and the names of
internal tables, services, paths and repositories.

Two sets of rules:

- ``EVERYWHERE`` runs on every tracked text file;
- ``DATA_TEXTS`` is stricter and runs on the generated or copied data texts
  (``docs/schema.json``, the data catalog in its three formats), where a percentage
  or a cut-off is nearly always a rule of ours. ``ALLOWED`` holds the exact
  phrases that may stay, each with the reason.

Internal names are kept as short hashes, so this public file does not list them.
To add one: ``python3 scripts/public_text_gate.py --hash NAME``.

The two generators import ``cut``: ``sync_mcp_manifest.py`` and
``generate_catalog.py`` run every description through it, so a text that arrives
from upstream with a recipe in it is published without the recipe.

Usage:
  python3 scripts/public_text_gate.py            # exit 1 and list every hit
  python3 scripts/public_text_gate.py --hash X   # print the entry for a name
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import re
import subprocess
import sys
import zipfile
from dataclasses import dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

EVERYWHERE: dict[str, re.Pattern[str]] = {
    "score weight": re.compile(
        r"\(\s*[-−]\s?0?\.\d+\s*\)|\bweighted by [^.()\n]{0,60}\([^)\n]*\d[^)\n]*\)", re.IGNORECASE
    ),
    "score formula": re.compile(
        r"\b(?:confidence|score|composite|rating)\b[^.\n]{0,80}? [×*] [a-z][\w-]*(?: [\w-]+)? [×*] [a-z]",
        re.IGNORECASE,
    ),
    "evidence order": re.compile(
        r"\b(?:in|by) (?:order of )?(?:evidence|precedence) (?:order|first)\b|\border of (?:evidence|precedence)\b"
        r"|\bstrongest evidence\b|\bevidence (?:order|ladder)\b|\bwaterfall approach\b",
        re.IGNORECASE,
    ),
    "corpus cut-off": re.compile(
        r"(?:[<>≤≥]|\b(?:fewer than|less than|at least|more than|under|over))\s*\d[\d ,]*\s+"
        r"(?:facts\b|times in\b|(?:distinct )?(?:issuers|filers)\b)",
        re.IGNORECASE,
    ),
    "vague source": re.compile(r"\bfree public sources?\b(?:: )?", re.IGNORECASE),
    "machine path": re.compile(r"/home/(?!runner\b)\w|/Users/\w|/mnt/\w|~/[A-Z]\w*Projects\b"),
    "private repository path": re.compile(
        r"(?<![\w/.:@-])[a-z][a-z0-9-]{2,}:[\w.-]+(?:/[\w.-]+)*\.(?:py|sql|tsx?|mjs|ya?ml|toml|jsonc?|md|sh)\b"
    ),
    "private repository link": re.compile(r"github\.com/valuein/(?!valuein(?![\w-]))[\w.-]+"),
}

DATA_TEXTS: dict[str, re.Pattern[str]] = {
    "percentage": re.compile(r"\d\s?%|\d\s+percent\b"),
    "count out of a sample": re.compile(r"\b\d[\d,]*\s+of\s+\d[\d,]*\b"),
    "weight": re.compile(
        r"\b(?:minus|up to)\s+0\.\d|(?<!>= )\b0\.\d+\s+(?:for|when|each)\b|\ba (?:third|quarter|fifth) of\b",
        re.IGNORECASE,
    ),
    "threshold": re.compile(
        r"\b(?:at least|at most|fewer than|more than|beyond|under|over|above|below)\s+(?:a\s+)?"
        r"(?:\d[\d,]*(?:\.\d+)?\b|a (?:third|quarter|fifth)\b)"
    ),
    "industry code range": re.compile(r"\bSIC \d{4}-\d{4}\b"),
    "file or hash name": re.compile(
        r"\b(?:services|configs|scripts|utils|pipeline)/|\.(?:py|yml|yaml|csv)\b|SHA-?256",
        re.IGNORECASE,
    ),
    "other vendor": re.compile(
        r"[;.]?\s*(?:Closest )?\b(?:bloomberg|factset|refinitiv|capital\s?iq|compustat)\b[^.;]*",
        re.IGNORECASE,
    ),
    "tag choice": re.compile(
        r"\btags? (?:ranks?|first)\b|\bno (?:raw )?tag maps\b|\bf(?:alls?|ell) (?:back to us-gaap|through)\b"
        r"|\b(?:starts-with|keyword|pattern|rule) (?:tier|match|heuristic)\b",
        re.IGNORECASE,
    ),
    "filing used as an example of a rule": re.compile(r"\b\d{10}-\d{2}-\d{6}\b"),
}

#: Exact phrases that may stay in a data text, with the reason. Each must still be in use.
ALLOWED: dict[str, str] = {
    "Closest Bloomberg field mnemonic": "says what the column bloomberg_equivalent holds",
    "0.22 = 22%": "how to read a fraction",
    "0.37 is 37 %": "how to read a fraction",
    "'more than 10%'": "quotes a filing that states no figure",
    "From about 87% (business, the lowest) to 99%": "measured accuracy of company_statement",
    "about 92% of hand-read new_note rows": "measured accuracy of filing_note.change_type",
    "about 92% of rows": "measured spread of fact.confidence_score",
    "about 0.3% of price-checkable lines": "measured accuracy of 13F holdings",
    "within 0.5% of the official close on at least 98% of days": "what price grade A promises",
    "within 2% on at least 95%": "what price grade B promises",
    "(5%+ stakes)": "the SEC's own reporting threshold",
    "the SEC accession number (0000320193-23-000064)": "shows the format of an accession number",
    "Below 100 % = underwriting profit": "how to read an insurer's combined ratio",
    "Sub-100 % means underwriting": "how to read an insurer's loss ratio",
    "(20-50% ownership": "the accounting definition of an equity-method investee",
    "(21% post-TCJA, 35% pre-2018)": "the US statutory tax rate",
    "regulatory minimum for well-capitalized banks is 8 %. Below 6 %": "Basel III, a public rule",
    "Basel III minimum is 10.5 %": "Basel III, a public rule",
    "above -1.78 the accounts resemble": "the published reading of the Beneish M-Score",
}

#: First 12 hex digits of the SHA-256 of an internal table, constant, service or repository name.
INTERNAL_NAME_HASHES = frozenset(
    {
        "035cc475b6d1",
        "068d9ca135f3",
        "0a1bfb53f4d1",
        "0f9c7c732fae",
        "1cce7ad0b054",
        "2dd87420c9bf",
        "34083c2cd318",
        "3591d7a46e0c",
        "4b81fc16767b",
        "4c91f45130c6",
        "5eda9a68a937",
        "620c680517ee",
        "6bb76c0c1f58",
        "6c14601566f0",
        "6e64bb9bab41",
        "6ef4c674c72a",
        "7bd01f13c719",
        "838d03b2f718",
        "83feb8900a87",
        "85b7d025d539",
        "9ef9966019b3",
        "a09f293d40ec",
        "c73df5ea6c69",
        "cee27a24489b",
        "d267b8b225ea",
        "ea0485505158",
        "ed719161b1df",
        "fddb5ca8d251",
    }
)
_TOKEN = re.compile(r"[A-Za-z][A-Za-z0-9]*(?:[_-][A-Za-z0-9]+)+")

#: Files whose subject is the thing a rule looks for.
EXEMPT_FILES: dict[str, str] = {
    "scripts/public_text_gate.py": "holds the patterns",
    "tests/test_public_text_gate.py": "holds made-up examples of every pattern",
    "tests/test_check_notebook_scope.py": "tests that notebooks with a local path are refused",
}
DATA_TEXT_FILES = ("docs/schema.json", "docs/data_catalog.json", "docs/data_catalog.md")
WORKBOOK = "docs/DATA_CATALOG.xlsx"
#: The workbook's copy of the FASB taxonomy: their definitions, not ours.
TAXONOMY_SHEET = "4. Core Taxonomy"


@dataclass(frozen=True)
class Finding:
    """One text that breaks a rule."""

    rule: str
    excerpt: str


def name_hash(name: str) -> str:
    """Return the entry of ``INTERNAL_NAME_HASHES`` for a name."""
    return hashlib.sha256(name.lower().encode()).hexdigest()[:12]


def findings(text: str, *, data_text: bool = False) -> list[Finding]:
    """Return every rule the text breaks.

    Args:
        text: Any public text.
        data_text: Apply the stricter ``DATA_TEXTS`` rules too.
    """
    rules = EVERYWHERE | DATA_TEXTS if data_text else EVERYWHERE
    if data_text:
        for phrase in ALLOWED:
            text = text.replace(phrase, "")
    out = [
        Finding(rule, " ".join(text[max(0, m.start() - 30) : m.end() + 30].split())[:160])
        for rule, pattern in rules.items()
        for m in pattern.finditer(text)
    ]
    out += [
        Finding("internal name", m.group(0))
        for m in _TOKEN.finditer(text)
        if name_hash(m.group(0)) in INTERNAL_NAME_HASHES
    ]
    return out


_BRACKETS = re.compile(r"\s*\([^()]*(?:\)|$)")
_SENTENCE = re.compile(r"(?<=[.!?])\s+(?=[A-Z`'\"(])")


def cut(text: str, *, data_text: bool = False) -> str:
    """Return the text without the parts that break a rule, and unchanged when none does.

    The smallest cut that works is taken: a vague source or another vendor's code is
    taken out of its sentence, then a bracket, then the whole sentence.
    """
    if not findings(text, data_text=data_text):
        return text
    text = EVERYWHERE["vague source"].sub("", text)
    if data_text:
        kept = {f"\0{n}\0": phrase for n, phrase in enumerate(ALLOWED)}
        for mark, phrase in kept.items():
            text = text.replace(phrase, mark)
        text = DATA_TEXTS["other vendor"].sub("", text)
        for mark, phrase in kept.items():
            text = text.replace(mark, phrase)
    for bracket in _BRACKETS.findall(text):
        without = text.replace(bracket, "", 1)
        if len(findings(without, data_text=data_text)) < len(findings(text, data_text=data_text)):
            text = without
    return " ".join(s for s in _SENTENCE.split(text) if not findings(s, data_text=data_text))


_STRING = re.compile(r"<(is|si)>(.*?)</\1>", re.DOTALL)
_SHARED_CELL = re.compile(r'<c [^>]*t="s"[^>]*>\s*<v>(\d+)</v>')


def workbook_text(path: Path) -> str:
    """Return the words of the catalog workbook, the FASB taxonomy sheet left out."""

    def words(xml: str) -> list[str]:
        """Return the plain text of every string in a workbook part."""
        return [html.unescape(re.sub(r"<[^>]+>", "", m.group(2))) for m in _STRING.finditer(xml)]

    out: list[str] = []
    with zipfile.ZipFile(path) as book:
        names = re.findall(r'<sheet [^>]*name="([^"]+)"', book.read("xl/workbook.xml").decode())
        shared: list[str] = []
        if "xl/sharedStrings.xml" in book.namelist():
            shared = words(book.read("xl/sharedStrings.xml").decode())
        for number, name in enumerate(names, start=1):
            if html.unescape(name) == TAXONOMY_SHEET:
                continue
            sheet = book.read(f"xl/worksheets/sheet{number}.xml").decode()
            out += words(sheet) + [shared[int(i)] for i in _SHARED_CELL.findall(sheet)]
    return "\n".join(out)


def scan(root: Path = REPO_ROOT) -> list[tuple[str, Finding]]:
    """Check every tracked file and return (file, finding) pairs."""
    listed = subprocess.run(
        ["git", "ls-files", "-z"], cwd=root, capture_output=True, text=True, check=True
    ).stdout
    hits: list[tuple[str, Finding]] = []
    for rel in filter(None, listed.split("\0")):
        path = root / rel
        if rel in EXEMPT_FILES or not path.is_file():
            continue
        if rel == WORKBOOK:
            hits += [(rel, hit) for hit in findings(workbook_text(path), data_text=True)]
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue  # an image or another binary file
        if rel.endswith(".json"):
            text = json.dumps(json.loads(text), indent=0, ensure_ascii=False)
        hits += [(rel, hit) for hit in findings(text, data_text=rel in DATA_TEXT_FILES)]
    return hits


def main(argv: list[str] | None = None) -> int:
    """Run the gate, or print the hash of a name."""
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n", 1)[0])
    parser.add_argument("--hash", metavar="NAME", help="print the entry for an internal name")
    args = parser.parse_args(argv)
    if args.hash:
        print(name_hash(args.hash))
        return 0
    hits = scan()
    for rel, hit in hits:
        print(f"{rel}: {hit.rule}: {hit.excerpt}")
    if hits:
        print(
            f"\n✗ {len(hits)} public text(s) say how the data is produced. Say what it means and how to use it; "
            "a generated file is fixed in its generator or at its source, never by hand.",
            file=sys.stderr,
        )
        return 1
    print("✓ public texts say what, not how")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
