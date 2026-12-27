# Accuracy

How accurate the figures are, how we measure it, and a script that lets you test the data yourself.

| File | What it holds |
|---|---|
| [`baseline.json`](baseline.json) | **The measured score.** S&P 500 universe, evaluable annual filings only; a filing is "clean" when it passes every check of the score. Latest: <!-- accuracy:standardized_facts.by_era.modern_2010_onward.accuracy_pct:pct -->96.78 %<!-- /accuracy --> modern-era (≥ 2010), <!-- accuracy:standardized_facts.overall.accuracy_pct:pct -->97.84 %<!-- /accuracy --> overall, <!-- accuracy:standardized_facts.overall.filings:count -->21,295<!-- /accuracy --> filings. Re-measured after each full production run |
| [`methodology.md`](methodology.md) | What the score means, how it is measured, what it leaves out |
| [`identities.json`](identities.json) | The standard accounting equations by name, with a plain formula and the accounting rule each comes from |
| [`../../scripts/accuracy/accuracy_check.sql`](../../scripts/accuracy/accuracy_check.sql) | A DuckDB script that tests those equations on the free sample |

## Test the data yourself

```bash
# The sample needs no token:
duckdb -c "INSTALL httpfs" -c "LOAD httpfs" -c "SET force_download = true" \
       -c ".read scripts/accuracy/accuracy_check.sql"
```

`force_download` fetches each table in one request; without it DuckDB asks for hundreds of small ranges and the no-token limit of 60 requests a minute answers HTTP 429.

The script takes the latest annual filing of each current and former S&P 500 company for each year, tests the equations, and lists the largest misses with a link to the SEC filing. On the sample of 26 December 2026 it ran 44,621 tests on 3,382 filings, and 244 missed.

Prefer not to depend on our servers? Save the four tables the script reads (`fact`, `filing`, `entity`, `index_membership`) as local files named exactly like the table (no extension), point `valuein_bucket_base` at the folder, and run the same script.

## What the script does not reproduce

**It does not reproduce the published score.** The score uses more checks than the script, reads lines of the filing that the script leaves out, and covers the full history, not the sample's recent years. The score counts filings; the script counts tests. So the two results differ, and a miss in the script can be a filing that counts as clean in the score, or the other way round. [`methodology.md`](methodology.md#3-what-the-script-does-and-does-not-reproduce) names what is left out, and what the score does not count as a failure.

What you can check without trusting us: every equation in the script, every figure it reads, and the SEC filing each figure came from.

## Questions

* **How should I read the headline?** As the share of evaluable S&P 500-universe annual filings that pass every check of the score (<!-- accuracy:standardized_facts.by_era.modern_2010_onward.accuracy_pct:pct -->96.78 %<!-- /accuracy --> modern-era, <!-- accuracy:standardized_facts.overall.accuracy_pct:pct -->97.84 %<!-- /accuracy --> overall at the <!-- accuracy:measured_at:date -->2026-12-26<!-- /accuracy --> measurement), never as a claim about the full universe of 28,000+ companies. A filing that fails one check is not a filing full of errors: `baseline.json` ranks the failing checks in `top_remaining_pareto`.

* **Why are some facts not mapped to a standard name?** Companies use thousands of tags, many of them their own. A fact whose tag has no standard name stays in the data with `standard_concept = 'Other'`. For most of them that is right; the rest are gaps we still have to close, counted in [`baseline.json`](baseline.json) (`unstandardized_facts`).

* **Where can I run this on more history?** Set `valuein_bucket_base` to your plan's URL (the free Benchmark token covers 1993 to today) and run the same script. It always reads S&P 500 members, current and former.

* **What if I want a stricter test?** Set `valuein_tolerance` before you run the script: it is the largest gap that still passes, as a share of the largest figure in the equation. `0` asks for an exact match.

* **I found a figure that differs from its filing.** Open a [data-quality issue](https://github.com/valuein/valuein/issues/new/choose) with the `fact_id`.

_Index names are trademarks of their owners; Valuein is not affiliated with or endorsed by any index provider._
