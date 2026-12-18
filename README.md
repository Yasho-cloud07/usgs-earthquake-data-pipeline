# USGS Earthquake Data Pipeline (QuakeLedger)

**A self-checking pipeline that keeps a public dataset trustworthy when its source silently rewrites history.**

Public feeds such as the USGS earthquake catalog correct magnitudes, promote events from `automatic` to `reviewed`,
and delete events after publication. A dashboard that simply overwrites yesterday's numbers cannot answer
"what did we report last week, and why is it different now?" QuakeLedger detects every change, quarantines bad
records, survives crashes and duplicate or out-of-order deliveries, and can reproduce any past report exactly.

## Latest measured results

<!-- RESULTS:START -->
**Data:** REAL USGS DATA (M2.5+, 30 days to 2026-12-18), measured on a Jetstream2 VM.

| Metric | Value |
|---|---|
| Events loaded | 2,401 (109 automatic, 2,292 reviewed) |
| Re-fetch of same window | 0 inserted, 2,401 unchanged, 0 revised |
| Archive integrity (SHA-256) | intact |
| Replay from raw files | match (identical history fingerprint) |
| Failure-injection scenarios | 17 of 17 pass |
| Tests / dbt | 53 pass / 32 of 32 (24 data tests) |

Revisions: none observed yet in the short window; the rate grows with fetch frequency and time. Simulated demo numbers are never written here.
<!-- RESULTS:END -->

## What it does
1. **Fetch** from the USGS FDSN API with retries (exponential backoff + jitter), splitting windows over the 20,000-event limit.
2. **Archive** every raw response untouched with a SHA-256 manifest (`verify`, and `replay` rebuilds everything from it).
3. **Validate** against a YAML data contract: bad rows are quarantined with the reason; schema drift, truncation or
   checksum failure reject the whole file; new unknown fields load with a warning.
4. **Version** changes (SCD type 2): revisions create a new version; "touched but unchanged" is not counted as a revision;
   out-of-order data is ignored; vanished events become tombstones; a mass-delete guard rejects partial responses.
5. **Record** every attempt in a run ledger; one transaction per file, so a crash leaves nothing half-applied.
6. **Model** a star schema with dbt (24 data tests, 4 of them custom invariants) and export partitioned Parquet.
7. **Report** an HTML data-quality page and point-in-time ("as-of") queries.

## Failure scorecard
17 injected failures, each checked automatically (`make scorecard` writes [docs/failure_scorecard.md](docs/failure_scorecard.md)):
corrupt or truncated file, schema drift (rename and additive), impossible values, duplicate rows, duplicate and
byte-identical deliveries, late correction with as-of reproduction, deletion, out-of-order delivery, stale replay that must
not resurrect deleted events, partial response, mid-transaction crash, replay determinism, and archive tampering.
All faults are injected into SYNTHETIC USGS-format data and labeled as such.

## Quick start
Requires Python 3.10-3.13 and `make` (tested on 3.10 and 3.13). No credentials of any kind.
```bash
make setup            # virtualenv + pinned dependencies
make test             # 50+ tests incl. all failure scenarios (offline, a few seconds)
make demo             # offline SIMULATED demo -> data_demo/report/index.html
make ROOT=data_demo gold queries verify replay
make live             # REAL USGS data (needs outbound HTTPS); updates the results block above
make gold             # dbt build + tests on the live warehouse
make bench            # CSV vs Parquet vs partitioned Parquet on this machine
make teardown         # remove generated files and the virtualenv
```
Docker: `docker compose run --rm checks` (offline) or `docker compose run --rm live`.
Step-by-step for a Jetstream2 VM: [docs/VM_RUNBOOK.md](docs/VM_RUNBOOK.md).

Reproduce a past report (UTC): `python -m quakeledger asof 2026-12-14T09:00:00` (example timestamp from the simulated demo).
Simulated-demo outputs for reference: [docs/examples/](docs/examples/).

## Layout
```
config/contract.yaml        data contract (rules, severities, drift and delete guards)
src/quakeledger/            fetch, bronze archive, contract, pipeline (SCD2 loader), report, CLI, scenarios
sql/queries/                window functions (ROW_NUMBER, LAG, RANGE frames), CTEs, EXPLAIN
dbt/                        staging views, star schema, 24 data tests
tests/                      unit tests, failure scenarios, local-HTTP-server test of the live path
scripts/                    VM setup/run scripts, format benchmark
docs/                       architecture and trade-offs, scorecard
```

## Honest limits
- Revision statistics only see changes **between fetches**; run `make live` repeatedly (cron) to build history.
- Event ids can change when networks merge solutions; the loader records this as a tombstone with a reason, it does not
  yet merge histories across ids.
- DuckDB and Parquet stand in for a warehouse and lakehouse; nothing here is distributed. In-repo orchestration is
  retries + ordered steps + a step log, not Airflow or Dagster.
- The live USGS call is exercised in tests against a local HTTP server, and against USGS itself only when you run `make live`.

Data: USGS ComCat, U.S. public domain, credit USGS. See [DATA_CARD.md](DATA_CARD.md). Code: MIT, see [LICENSE](LICENSE).
