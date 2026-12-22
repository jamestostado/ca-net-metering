# Validation Log

A record of every data-quality check: what was checked, what was found, and what was done about it. Entries are added as the work happens, not reconstructed afterward.

**Columns:**
- **ID:** `V-###`, in order
- **Date:** when the check was run
- **Source:** dataset or system checked
- **Check:** what was tested (row count, missing values, duplicates, range, units/period, reconciliation, access)
- **Result:** what was found, with numbers where available
- **Action:** what was done (or "none needed" / "open")
- **Commit:** short hash of the commit with the fix or query

| ID | Date | Source | Check | Result | Action | Commit |
|---|---|---|---|---|---|---|
| V-001 | 2026-12-21 | NREL NSRDB API | Access / credentials | API key and email were hard-coded in the scraping notebook, and saved cell outputs contained the email and download URLs. | Rotated API key; notebook now reads the key and email from local files that are never committed; outputs cleared; `grep` check confirmed 0 matches for the old key, the email, and the S3 URLs. | _(cd82256)_ |
| V-002 | 2026-12-21 | NREL NSRDB API | Source access | The API domain moved from developer.nrel.gov to developer.nlr.gov (NREL renamed National Laboratory of the Rockies; old domain shut down May 2026). | Updated `BASE_URL` in the notebook. Endpoint path still to be verified against the NLR docs before re-running downloads. | _(cd82256)_ |
| V-003 | 2026-12-21 | California DGStats | Data version | Downloaded the Interconnected Applications data set, with Data Key and Read Me. Site lists data as current as of 2026-10-31. | Recorded cutoff date; row count check pending the load into `raw`. | — |
V-004	2026-12-21	California DGStats	Schema consistency across files	The download contains 5 CSV files with 4 different header layouts: (a) "Location ID" present in 3 files, missing in 2; (b) Generator columns run 1–11 in 3 files, 1–10 in 2; (c) "Match Somah Application" and "Received Ca Rebate" appear in opposite order. Column counts: 122, 121, 119, 118.	Built raw.dgstats_apps with the union of all 122 columns. Each file is loaded with its own column list, so fields map by name rather than position; columns a file lacks stay NULL.	(f14a156)
V-005	2026-12-21	California DGStats	File structure (non-data lines)	First load attempt failed at line 485,706 of PGE_..._Historical-Jan2020.csv (its last line): a footer Generated 2026-12-02T18:19:03…, not a data row. Shows the files were generated 2026-12-02 (data current as of 2026-10-31).	Load reads each file through grep -Ev "^Generated <date>T", which drops only footer lines; original files unchanged. Expected rows per file = wc -l − 2 (header + footer). Footer presence in all 5 files: (confirm with tail -n 1).	(42658c7)
| V-006 | 2026-12-21 | California DGStats | Row count reconciliation (file vs. table) | `raw.dgstats_apps` = 2,398,877 rows. Per file, rows loaded = `wc -l` − 2 for all 5 files. By utility: PGE 1,126,917; SCE 857,382; SDGE 414,578; sum matches total; no NULL utility. Utility codes are PGE/SCE/SDGE (no "&"), unlike the rate tables. | None needed for counts. Utility-name mismatch to be handled by `clean.utility_map` (Day 3). Duplicates across the Jan-2020 file boundary to be checked Day 2. | 8c30dec |
| V-007 | 2026-12-21 | NSC rates (SCE, SDG&E, PG&E) | Row count (scrape vs. table) | `raw.nsc_rates` = 440 rows: SCE 192, SDG&E 192, PG&E 56 (28 per PDF). Matches the notebook's saved row count: _(yes/no)_. PG&E PDFs overlap Jan 2024–Apr 2025 (16 months appear twice, kept in raw). SCE has 3 more rows than the 189 seen in Nov 2026. | Overlap to be removed in `05_clean_rates.sql` (expected 40 unique PG&E months). SCE/SDG&E month coverage to be confirmed by a period-gap check (Day 2). | _(ac9313b)_ |
| V-008 | 2026-12-21 | NSC rates | Missing values (year_text) | SCE 192/192 missing (expected: SCE publishes month and year in one field); SDG&E 0/192; PG&E 0/56. | None in raw. SCE year to be parsed from month_text in `05_clean_rates.sql`. | _(ac9313b)_ |
| V-009 | 2026-12-22 | NREL NSRDB | Scope / dataset choice | Original loop requested GOES Aggregated (30-min, multi-year) for 148 point groups; crashed partway in Nov 2026. Project needs only the hourly solar shape and typical-year production per utility area. | Switched to GOES TMY v4.0.0, pinned to tmy-2024, hourly, 5 points in IOU territory (Fresno, San Jose, Long Beach, San Bernardino, San Diego). Multi-year variation is covered by NASA POWER monthly data. | _(add hash)_ |
| V-010 | 2026-12-22 | NSRDB TMY | Row count (API vs. table) | `raw.nsrdb_tmy` = 43,800 rows: 8,760 per location × 5 (365 × 24, no leap day), matching the notebook's per-request counts. Default response has no `tmy_year`; the `Year` column gives the source year for each month. | None needed. | _(add hash)_ |
