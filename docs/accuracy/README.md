# Accuracy proof

Public, reproducible evidence for the accuracy claims in the Valuein
README and pricing page. Three files, all citable, all runnable:

| File | Purpose |
|---|---|
| [`methodology.md`](methodology.md) | Narrative — definitions, the identity rules, how we calibrate up from the raw baseline, limitations |
| [`identities.json`](identities.json) | Machine-readable catalog of every identity (formula, tolerance, severity, citation) — generated from the engine's catalogue; its error-severity rules are the set `baseline.json` was graded against |
| [`baseline.json`](baseline.json) | **The measured source of truth.** Latest snapshot (S&P 500 universe, evaluable filings only, "clean" = passes every error-severity identity): <!-- accuracy:standardized_facts.by_era.modern_2010_onward.accuracy_pct:pct -->93.85 %<!-- /accuracy --> modern-era (≥ 2010), <!-- accuracy:standardized_facts.overall.accuracy_pct:pct -->95.42 %<!-- /accuracy --> overall, <!-- accuracy:standardized_facts.overall.filings:count -->19,864<!-- /accuracy --> annual filings. Regenerated from a production run; the exact filing counts and figures are always in the file itself. |
| [`../../scripts/accuracy/accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql) | Self-contained DuckDB script that reproduces the measurement — defaults to the free sample tier |

## TL;DR for customers

> *"Valuein measures mathematical consistency on S&P 500 annual filings against SEC's own canonical `companyfacts` API — see [`baseline.json`](baseline.json) for the current measured figure (the honest ≥ 2010 modern-era result). Each tolerance choice is citable to FactSet PIT methodology, FASB ASC, or Penman §8-10, and re-running the measurement is one DuckDB command."*

```bash
# The sample tier needs no token:
duckdb -c "INSTALL httpfs" -c "LOAD httpfs" -c "SET force_download = true" \
       -c ".read scripts/accuracy/accuracy_check.sql"
```

`force_download` fetches each table in one request; without it DuckDB asks for hundreds of small ranges and the no-token limit of 60 requests a minute answers HTTP 429.

The sample is a five-year window of the current data, so its headline differs from `baseline.json`, a dated measurement of the full history since 1993; the script prints the sample's own figure. With a token, point `valuein_bucket_base` at your tier for more history of the same S&P 500 companies.

Prefer zero third-party trust? Save the four tables the script reads (`fact`, `filing`, `entity`, `index_membership`) as local files named exactly like the table (no extension), point `valuein_bucket_base` at the folder, run the same script.

## How this differs from other data vendors

* **The SQL is open.** Every other commercial financial data vendor publishes accuracy claims you can't independently verify. Ours runs against their data + ours, in DuckDB, in front of you.
* **The identities are cited.** Each tolerance is anchored to a public source (FactSet PIT v3.4, FASB ASC, Penman, Ohlson 1995) — not "internal best practices".
* **The skips are documented.** When an identity does not apply to a sector, the reason is in its `identities.json` description. Some identities also have an upper bound: a gap above it means the filer presents the statement in a way the simple equation does not describe, and it is not counted as an error. The bounds are written next to each identity in [`accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql).
* **The number is re-derivable.** [`baseline.json`](baseline.json) is a snapshot re-committed from a production accuracy run (the run itself lives upstream in the data-pipeline repo). Re-run the SQL yourself any time — if a sector convention changes or a filer breaks the tagging, the script shows it.

## Questions

> **`identities.json` is generated.** `scripts/generate_identities.py` builds it from the QA engine's identity catalogue (`scripts/QA/identities.sql` upstream), active identities only. Its error-severity rules and tolerances equal `baseline.json` `identity_set` (pinned by `tests/test_generate_identities.py`), so the published copy is the set the headline figure was graded against.

* **How should I read the headline?** As the share of evaluable S&P 500-universe annual filings that pass every error-severity identity (<!-- accuracy:standardized_facts.by_era.modern_2010_onward.accuracy_pct:pct -->93.85 %<!-- /accuracy --> modern-era, <!-- accuracy:standardized_facts.overall.accuracy_pct:pct -->95.42 %<!-- /accuracy --> overall at the <!-- accuracy:measured_at:date -->2026-12-13<!-- /accuracy --> measurement), never as a claim about the full universe of 28,000+ companies. The identities use the NCI-inclusive equity concept (`TotalEquity`), as consolidated statements are prepared. The failing identities are ranked in `baseline.json` `top_remaining_pareto`. The current figure is always in [`baseline.json`](baseline.json); re-derive it yourself with the SQL.

* **Why isn't unstandardized accuracy higher?** Because there are still us-gaap tag aliases (`SalesRevenueNet`, `CashAndCashEquivalentsPeriodIncreaseDecrease`, etc.) that should be in our catalog but aren't yet, plus genuine long-tail XBRL disclosures. The current mapping-gap rate is reported in [`baseline.json`](baseline.json) (`unstandardized_facts`); closing it is ongoing pipeline work.

* **Where can I run this against the full history?** Set `valuein_bucket_base` to your tier's URL (the free Benchmark token covers 1993 to today) and re-run the same script. It always grades S&P 500 members, current and former.

* **What if I disagree with a tolerance?** Change it in the `identities` table at the top of [`accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql) (it repeats the values of [`identities.json`](identities.json)) and re-run the script. You'll see how much of the measured accuracy in [`baseline.json`](baseline.json) survives your stricter rules. That's the whole point of publishing the file.

_Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider._
