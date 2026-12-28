# Methods

How the data were prepared and analyzed, what was assumed, and what the results can and cannot show. Every figure in the memo traces to a query in `/sql` or a notebook in `/analysis`; checks are recorded in [`validation_log.md`](validation_log.md) (entries cited as V-###).

*Status: draft, started 2026-12-27. Sections 5 and 6 are completed during the analysis (12/28–12/31).*

---

## 1. Policy background (verified against CPUC sources, 2026-12-27)

| Tariff | For new customers | Export compensation |
|---|---|---|
| **NEM 1.0** | Created 1996 (SB 656). Closed when each utility reached its program limit: **SDG&E June 29, 2016; PG&E December 15, 2016; SCE July 1, 2017** | Exports credited at the retail rate; surplus left at the annual true-up paid at the Net Surplus Compensation (NSC) rate |
| **NEM 2.0** | Adopted in D.16-01-044 (January 28, 2016) under AB 327; available for applications through **April 14, 2023** | Same structure as NEM 1.0, plus a required time-of-use rate, interconnection fees and non-bypassable charges |
| **Net Billing Tariff (NBT, "NEM 3.0")** | Adopted in D.22-12-056 (December 15, 2022); applies to interconnection applications submitted **on or after April 15, 2023** | Exports credited at hourly values from the CPUC Avoided Cost Calculator (by month, weekday/weekend and hour), fixed for 9 years by application-year "vintage" |

NEM 1.0 and NEM 2.0 customers may stay on their tariff for 20 years from interconnection.

Sources: CPUC, "Net Energy Metering Rulemaking (R.)14-07-002"; CPUC, "Net Billing Tariff" (cpuc.ca.gov/nbt); CPUC, "NEM" key information page (cpuc.ca.gov/NEM).

## 2. Data sources

| Source | Version / coverage | Used for |
|---|---|---|
| California DGStats, Interconnected Applications | Data current to 2026-10-31 (files generated 2026-12-02) | Adoption (RQ1), system sizes (RQ2/RQ3), equity (RQ4) |
| Utility Net Surplus Compensation rates (SCE, SDG&E web tables; PG&E AB920 PDFs) | SCE, SDG&E 2011-01 to 2026-12; PG&E 2023-01 to 2026-04 | NEM 1.0/2.0 surplus compensation |
| NBT export rates (SCE and SDG&E MIDAS files; PG&E EEC price sheet PDF) | Vintage NBT25, calendar year 2027 | NBT scenario (RQ3) |
| EIA-861 Net Metering, 2025 | Utility level | Reconciliation |
| EIA-861 Sales to Ultimate Customers, 2025 | Bundled residential rows | Average retail price and household use |
| U.S. Census ACS 5-year, 2020-2024 | ZCTA | Equity (RQ4) |
| NREL/NLR NSRDB GOES TMY v4.0.0 | tmy-2024, hourly, 5 locations | Hourly solar production (RQ2/RQ3) |
| NASA POWER, ALLSKY_SFC_SW_DWN | Monthly, 2011-2022, 1° grid | Year-to-year solar variation; check on NSRDB |
| EIA-930 hourly balance, CAISO | 2019 and 2025 | Grid impacts / duck curve (RQ5) |

Out of scope: CEC QFER and Solar Footprints (V-037).

## 3. Definitions

| Term | Definition | Ref |
|---|---|---|
| Solar | `technology_type` contains "Photovoltaic" or "Solar PV" (the field is a comma-separated list; an exact match would miss over half of solar rows) | V-013, V-015 |
| Active | Status `Interconnected` as of the 2026-10-31 extract | V-017 |
| Net-metered | A NEM tariff is recorded (NEM 1.0, NEM 2.0, NBT) | V-028 |
| **Study population** | Solar AND active AND net-metered: **2,224,322 systems, 19,548.3 MW AC** | V-029 |
| Valid size | AC size > 0. Systems with size ≤ 0 are counted as systems but excluded from capacity totals (4,777, all PG&E) | V-016, V-019, V-029 |
| System | One DGStats application for one technology; a site can have more than one application | V-011, V-028 |

## 4. Data preparation

- **Three layers:** `raw` (as received, all text), `clean` (typed and standardized; a primary key enforces each table's grain), `analysis` (views). Data only move forward.
- **Safe conversion:** text is converted with functions that return NULL instead of failing, and every clean script counts the values that did not convert.
- **Notable source issues handled:** four header layouts across five DGStats files (V-004); file footers (V-005); multi-technology applications (V-011); EIA-930 layout change and header typos between 2019 and 2025 (V-023); EIA placeholder utilities 88888/99999 (V-034); an SDG&E Readme that does not match its file (V-036); time zones (V-033, V-036).
- **Cross-source reconciliation (V-027, V-028):** DGStats vs. EIA-861 at the end of 2025. After excluding solar with no NEM tariff, capacity agrees within 0.4% overall. PG&E's application count is 8.3% above EIA's; counting distinct sites reduces this to 1.5%. Which counting unit matches EIA differs by utility, likely because utilities report differently; this is not determinable from the data.

## 5. Analysis methods *(to be completed)*

### 5.1 Adoption trends (RQ1)
*Planned:* new and cumulative systems and MW by approval year, utility, sector and tariff (`v_adoption_by_year`, `v_adoption_detail`).

### 5.2 Customer savings (RQ3)
*Planned:* annual bill for a typical home in each utility area under three scenarios (no solar; NEM 2.0; NBT).

| Input | Value / source |
|---|---|
| Household use | 2025 average bundled residential use per customer, by utility (EIA-861): PG&E 464, SCE 474, SDG&E 367 kWh/month |
| Retail price | 2025 average bundled residential price (EIA-861): PG&E $0.375, SCE $0.315, SDG&E $0.458 per kWh |
| Solar production | NSRDB typical-year hourly irradiance at the utility's locations (method to be documented) |
| NBT export rates | Vintage NBT25, calendar year 2027, generation + delivery, by month / day type / hour |
| Self-consumption share | Share of solar output used on-site. **Central value and range: see 5.2.1** |

#### 5.2.1 Self-consumption assumption
No hourly household load data are used. Instead, a fixed share of solar output is assumed to be used on-site, with sensitivity cases. A Lawrence Berkeley National Laboratory analysis of residential systems sized to meet 75% of annual consumption found that about 50% of PV generation was exported on average, with wide variation between customers (Barbose, LBNL presentation to the Utah PSC). *Central value and range to be confirmed 12/29.*

### 5.3 Exports and utility revenue (RQ2) *(to be completed)*
### 5.4 Equity (RQ4)
*Planned:* residential systems per 1,000 owner-occupied units by ZCTA income quintile (`v_zip_equity`), restricted to ZCTAs served by the three utilities and with ≥ 100 occupied units.
### 5.5 Grid impacts (RQ5)
*Planned:* average hourly CAISO demand, solar and demand net of solar by season, 2019 vs. 2025 (`v_duck_curve`).

## 6. Simplifications and limitations

1. **Retail price:** the savings model uses each utility's average bundled residential price, not the specific time-of-use rate required for NEM 2.0/NBT customers. CCA customers pay their CCA's generation rate and receive its generation export rate; they are not modeled.
2. **Year mismatch:** retail prices are 2025 (EIA-861); NBT export rates are 2027 (latest year published for vintage NBT25 by all three utilities).
3. **Self-consumption** is assumed, not measured (5.2.1).
4. **Survivorship in adoption trends:** counts by approval year include only systems still active in October 2026.
5. **"Active"** is measured as of October 2026, not at the end of 2025, in the EIA reconciliation.
6. **PG&E capacity** excludes 4,777 systems with an invalid (≤ 0) size.
7. **ZIP vs. ZCTA:** the Census join is approximate; 99.7% of the study population is matched to a ZCTA with an income estimate (V-030).
8. **Solar resource** is represented by five locations (two per PG&E and SCE, one for SDG&E).

## References
- CPUC. *Net Energy Metering Rulemaking (R.)14-07-002.* cpuc.ca.gov
- CPUC. *Net Billing Tariff.* cpuc.ca.gov/nbt
- CPUC. *Net Energy Metering key information.* cpuc.ca.gov/NEM
- CPUC. *NEM 2.0 Evaluation ("Lookback Study") summary.* cpuc.ca.gov
- Barbose, G. Lawrence Berkeley National Laboratory, presentation to the Utah Public Service Commission. eta-publications.lbl.gov
- Data sources: see Section 2 and `data/README.md`.
