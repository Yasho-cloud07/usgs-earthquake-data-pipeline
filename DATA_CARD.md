# Data card

## Source
- **Dataset:** USGS ANSS Comprehensive Earthquake Catalog (ComCat), via the FDSN Event Web Service.
- **Endpoint:** `https://earthquake.usgs.gov/fdsnws/event/1/query` (GeoJSON). No account, API key or token is needed.
- **Documentation:** https://earthquake.usgs.gov/fdsnws/event/1/ and https://earthquake.usgs.gov/data/comcat/

## License and credit
USGS-authored data are in the U.S. public domain; USGS asks that it be credited as the source
(https://www.usgs.gov/information-policies-and-instructions/crediting-usgs).
Credit: *U.S. Geological Survey, Earthquake Hazards Program, ComCat.*

## What is collected
- Default pull: the last 30 days of events with magnitude 2.5 or higher, worldwide
  (`make live`; change with `--days` and `--min-mag`).
- Sampling: none beyond that filter. A window that matches more than 20,000 events is split in half
  automatically (the API limit is 20,000 events per request).
- Expected size: a few thousand events per 30-day window, a few MB of raw GeoJSON.

## What is stored
| Layer | Location | Content |
|---|---|---|
| Bronze | `data/bronze/*.geojson` + `manifest.jsonl` | Raw responses, never modified, with SHA-256 and fetch time |
| Warehouse | `data/warehouse/quakeledger.duckdb` | `events_history` (every version), `events_current` (view), `runs` (ledger), `findings` |
| Silver | `data/silver/` | Parquet export, partitioned by event year and month |
| Quarantine | `data/quarantine/<run_id>.jsonl` | Rejected records with the rule that rejected them |
| Gold | tables built by dbt in the same DuckDB file | `fact_earthquake`, `fact_revision`, `dim_date`, `dim_region`, `dim_mag_class`, `mart_revision_summary` |

## Transformations
1. Raw GeoJSON is validated against `config/contract.yaml`.
2. Valid records are flattened to typed columns (epoch milliseconds become UTC timestamps).
3. Tracked fields (magnitude, magnitude type, place, time, location, depth, status, type, station count,
   significance, tsunami flag, alert, network) are hashed; a different hash means a new version.
4. No records are altered or imputed. Nothing is deleted: removals are recorded as tombstone versions.

## Known limitations
- **Event ids can change.** USGS may switch an event's preferred id when networks merge solutions. The loader
  records a tombstone with reason `superseded_by:<new id>` when the old id appears in the new event's `ids`
  list, otherwise `absent_from_source`. A tombstone can therefore also mean "revised below the magnitude filter".
- **Only changes between our fetches are visible.** Revisions that happen and settle between two fetches are not seen.
  Revision statistics are a lower bound that grows with fetch frequency.
- **Revision rate reflects fetch history.** Treat the report's percentages as "revised since we first saw the event".
- The place text is free-form; the region dimension (text after the last comma) is a convenience, not a gazetteer.

## Privacy and sensitivity
Earthquake catalog data describe natural events, not people. No personal data is collected or stored.

## Synthetic data
Tests and the offline demo (`make demo`) use SYNTHETIC records generated in `src/quakeledger/synthetic.py` in the USGS
GeoJSON shape. They are labeled `SIMULATED` in the report and flagged `synthetic: true` in the manifest, and are never
mixed into live statistics without that label.
