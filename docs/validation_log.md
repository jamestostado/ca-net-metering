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
| V-001 | 2026-12-21 | NREL NSRDB API | Access / credentials | API key and email were hard-coded in the scraping notebook, and saved cell outputs contained the email and download URLs. | Rotated API key; notebook now reads the key and email from local files that are never committed; outputs cleared; `grep` check confirmed 0 matches for the old key, the email, and the S3 URLs. | _(13acbf7)_ |
| V-002 | 2026-12-21 | NREL NSRDB API | Source access | The API domain moved from developer.nrel.gov to developer.nlr.gov (NREL renamed National Laboratory of the Rockies; old domain shut down May 2026). | Updated `BASE_URL` in the notebook. Endpoint path still to be verified against the NLR docs before re-running downloads. | _(13acbf7)_ |
| V-003 | 2026-12-21 | California DGStats | Data version | Downloaded the Interconnected Applications data set, with Data Key and Read Me. Site lists data as current as of 2026-10-31. | Recorded cutoff date; row count check pending the load into `raw`. | — |
