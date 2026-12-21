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
V-004	2026-12-21	California DGStats	Schema consistency across files	The download contains 5 CSV files with 4 different header layouts: (a) "Location ID" present in 3 files, missing in 2; (b) Generator columns run 1–11 in 3 files, 1–10 in 2; (c) "Match Somah Application" and "Received Ca Rebate" appear in opposite order. Column counts: 122, 121, 119, 118.	Built raw.dgstats_apps with the union of all 122 columns. Each file is loaded with its own column list, so fields map by name rather than position; columns a file lacks stay NULL.	(add hash)
