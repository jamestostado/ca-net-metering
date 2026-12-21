# Requirements: Effectiveness of California Net Metering Policies

| | |
|---|---|
| **Version** | 0.1 (draft) |
| **Date** | 2026-12-02 |
| **Author** | James Tostado |
| **Status** | Approved scope; implementation starts 2026-12-21 |

---

## 1. Purpose

Evaluate how California's net metering policies have affected rooftop solar adoption, customer electricity costs, utility revenues, and grid operations, and recommend policy improvements.

The project has two goals:

1. **Analysis:** produce a policy memo and presentation that answer the research questions in Section 3.
2. **Reproducible data pipeline:** build a documented PostgreSQL data layer with explicit data-quality checks and cross-source reconciliation, so every number in the memo can be traced back to a SQL query in this repository.

## 2. Background

California has changed how rooftop solar customers are credited for electricity they export to the grid:

| Tariff | In effect for new customers | Export compensation (summary) |
|---|---|---|
| NEM 1.0 | Until 2016 | Exports credited at roughly the retail rate; annual surplus paid at the Net Surplus Compensation (NSC) rate |
| NEM 2.0 | 2016 to April 14, 2023 | Similar to NEM 1.0, with added non-bypassable charges and a time-of-use rate requirement |
| Net Billing Tariff ("NEM 3.0") | April 15, 2023 onward | Exports credited at hourly values from the CPUC Avoided Cost Calculator, which are generally well below retail |

> The details of each tariff will be verified against CPUC sources and cited in `docs/methods.md` before the memo is written.

## 3. Research questions

| # | Question | Primary data | Output |
|---|---|---|---|
| RQ1 | How has net metering participation changed over time, by sector, utility, and region? | DGStats interconnection data, EIA-861 | Trend charts; adoption view |
| RQ2 | How much energy is exported to the grid, and what is the effect on utility revenue? | DGStats, NSRDB / NASA POWER, utility rate tables, EIA-861 | Export estimate; cost-shift estimate |
| RQ3 | Do solar customers save money compared with non-solar customers, and how do savings differ across tariffs? | Utility rate tables, NEM 3.0 export rates, NASA POWER, EIA-861 | Modeled bills and payback periods under three scenarios |
| RQ4 | Do some demographic groups benefit more from net metering than others? | DGStats + U.S. Census ACS 5-year (ZIP / ZCTA) | Adoption by income quintile and homeownership rate |
| RQ5 | How does net metering affect grid operations during peak and off-peak hours? | EIA-930 (CAISO hourly), NSRDB | Hourly load profiles ("duck curve") |

## 4. Stakeholders (intended audience)

| Stakeholder | Interest |
|---|---|
| State and local policymakers / CPUC staff | Effects on equity, cost shift, and grid reliability |
| Utility planners (PG&E, SCE, SDG&E) | Revenue impact; timing of exports |
| Residential customers / advocates | Savings and payback under each tariff |
| Hiring managers (portfolio audience) | Reproducibility, SQL quality, validation practice |

## 5. Data sources

| Source | Content | Grain | Access | Status (as of 2026-12-21) |
|---|---|---|---|---|
| California DGStats, Interconnected Applications (californiadgstats.ca.gov) | Interconnected distributed generation applications: size, sector, utility, ZIP, date, tariff | One row per application | Download (data current as of 2026-10-31) | Downloaded with Data Key and Read Me; not loaded |
| SCE Net Surplus Compensation rates | Monthly NSC rate | Utility × month | Web scrape | Scraped; 2 rows need a parsing fix |
| SDG&E excess generation rates | Monthly NSC rate | Utility × month | Web scrape | Scraped |
| PG&E AB920 rate tables (2 PDFs) | Monthly NSC rate | Utility × month | PDF parse | 1 of 2 PDFs parsed |
| NEM 3.0 / Net Billing Tariff export rates | Hourly export values | Utility × hour × month | TBD | Source to be confirmed |
| EIA-861 | Net metering customers and capacity; average bills and rates | Utility × year | Download | Not pulled |
| EIA-930 | Hourly demand and generation (CAISO) | Balancing authority × hour | Download / API | Not pulled |
| CEC QFER (CEC-1304) | Power plant generation and ownership | Plant × period | Download | Not pulled |
| Solar Footprints in California | Solar footprint area, rooftop vs. ground-mount | Polygon (no install date) | ArcGIS API | Partially pulled (pagination needed) |
| NREL NSRDB | Hourly irradiance and weather | Grid point × hour | API (email delivery) | Partially downloaded |
| NASA POWER | Solar resource (file names indicate regional monthly, 2011–2022; to be verified) | Region × month | Download | Downloaded (west and east of LA) |
| U.S. Census ACS 5-year | Median household income, home ownership, race/ethnicity | ZCTA | API | Not pulled |

Row counts, year coverage, and file sizes are not listed here on purpose. They will be recorded in `docs/data_dictionary.md` once verified with SQL.

## 6. Functional requirements

### 6.1 Data layer (PostgreSQL)
- **FR-1** Create three schemas: `raw` (data as received), `clean` (typed, standardized, deduplicated), `analysis` (views used by the memo and dashboard).
- **FR-2** Load every source into `raw` without changes, using numbered SQL scripts in `/sql`.
- **FR-3** Do cleaning, standardization, and joins in SQL wherever practical. Python is used to fetch data and run the analysis.
- **FR-4** Standardize keys across sources: utility name, month (`DATE`, first of month), ZIP (5-character text), and units (kW, kWh, $/kWh).

### 6.2 Data quality and reconciliation
- **FR-5** For each source, run SQL checks for:
  - row counts compared with the source's documentation
  - missing values per column
  - duplicate keys
  - out-of-range or implausible values (e.g., negative kW, rates above $1/kWh, dates in the future)
  - unit and period mismatches
- **FR-6** Reconcile overlapping totals across sources. The main check compares DGStats net metering customer counts and capacity with EIA-861, by utility and year.
- **FR-7** Record each check in `docs/validation_log.md`: what was checked, the result, the action taken, and the commit.

### 6.3 Analysis
- **FR-8** Answer RQ1–RQ5 with Python (pandas) notebooks that read CSV exports of the `analysis` views.
- **FR-9** Model customer bills under three scenarios: no solar, NEM 2.0, and Net Billing Tariff. All assumptions must be stated.

### 6.4 Reporting
- **FR-10** Power BI report built on CSV extracts of the `analysis` views. Screenshots and a PDF export are stored in `/dashboard`.
- **FR-11** Policy memo and slide presentation.

## 7. Non-functional requirements

- **NFR-1 Reproducibility:** someone can rebuild the database from a fresh clone by following the README.
- **NFR-2 No large files or secrets in Git:** raw data is downloaded by script or by the instructions in `data/README.md`, and API keys live in `.env`, which Git ignores.
- **NFR-3 Traceability:** every number in the memo, README, or dashboard comes from a query or notebook in this repo.
- **NFR-4 Honest reporting:** tentative findings are labeled as tentative, and no impact metrics are invented.
- **NFR-5 Version control:** small, frequent commits with clear messages.

## 8. Out of scope

- Customer-level billing data (not public). Bills are modeled, not observed.
- Forecasting future adoption.
- Utilities other than PG&E, SCE, and SDG&E, except where they appear in statewide totals.
- Battery storage economics, beyond a qualitative mention in the recommendations.

## 9. Assumptions and constraints

- ZIP codes are matched to Census ZCTAs. The match is approximate, and this is documented as a limitation.
- Typical-customer parameters (system size, annual usage, share of generation exported) are modeling assumptions, cited where possible.
- Environment: Python on iPad (Carnets), PostgreSQL on a Mac, and the Power BI web service on a free license (no sharing, so screenshots and a PDF go in the repo).

## 10. Deliverables and schedule

| Phase | Dates | Deliverables |
|---|---|---|
| 1. Data layer | 2026-12-21 to 12-24 | `/sql` scripts 01–07, validation log, data dictionary |
| 2. Analysis | 2026-12-28 to 12-31 | Analysis notebooks, **policy memo, presentation** |
| 3. Portfolio | 2027-01-02 to 01-06 | Power BI report, README, methods doc, interview summary, resume bullets |

## 11. Acceptance criteria

- [ ] `sql/` scripts run in order on an empty database without errors.
- [ ] Every source has documented data-quality checks and a validation log entry.
- [ ] At least one cross-source reconciliation, with the size of the gap explained.
- [ ] Each research question is answered in the memo, with its evidence and caveats.
- [ ] README numbers match the query results.
- [ ] No secrets or large data files in the Git history.

## 12. Risks

| Risk | Mitigation |
|---|---|
| The NEM 3.0 export-rate source is hard to get | Use published utility summaries; label the scenario as an approximation |
| NSRDB downloads delayed or incomplete | Fall back to NASA POWER |
| DGStats and EIA-861 definitions differ | Document the differences; report the gap instead of forcing a match |
| Schedule slips | Cut order: equity regression → detailed modeling for one utility only → NSRDB |
