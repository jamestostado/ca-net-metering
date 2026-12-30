-- F-001 Year Over Year (YoY) (J.Tostado)

WITH yoy AS (
    SELECT utility,
           approved_year,
           new_systems,
           LAG(new_systems) OVER (PARTITION BY utility ORDER BY approved_year) AS prev_systems
    FROM analysis.v_adoption_by_year
)
SELECT utility,
       approved_year,
       new_systems,
       prev_systems,
       ROUND(100.0 * (new_systems - prev_systems) / NULLIF(prev_systems, 0), 1) AS pct_change
FROM yoy
WHERE approved_year BETWEEN 2015 AND 2025
ORDER BY utility, approved_year;


-- F-002  Median residential system size, 2023–2025 approvals (J. Tostado)
SELECT utility,
       COUNT(*)                                             AS systems,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP
             (ORDER BY system_size_dc_kw)::numeric, 2)      AS median_kw_dc,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP
             (ORDER BY system_size_ac_kw)::numeric, 2)      AS median_kw_ac
FROM clean.dgstats_apps
WHERE in_study_population
  AND size_valid
  AND customer_sector = 'Residential'
  AND approved_year BETWEEN 2023 AND 2025
GROUP BY utility
ORDER BY utility;


-- =====================================================================
-- RQ4 equity queries: add to sql/09_findings.sql
-- Unit of analysis: ZIP Code Tabulation Area (ZCTA) served by an IOU,
-- in the equity sample (ACS median household income present and at
-- least 100 occupied units). Income quintile 1 = lowest-income fifth of
-- ZCTAs (quintiles have equal numbers of ZCTAs, not of households).
-- ZCTA averages describe areas, not individual households.
-- =====================================================================


-- ---------------------------------------------------------------------
-- F-007  Residential solar adoption by ZIP income quintile (all years)
--   Rates are pooled: total systems / total owner-occupied units in the
--   quintile, so large and small ZIPs are weighted by their homes.
-- ---------------------------------------------------------------------
SELECT income_quintile,
       COUNT(*)                                                     AS zctas,
       MIN(median_hh_income)                                        AS min_income,
       MAX(median_hh_income)                                        AS max_income,
       SUM(owner_occupied)                                          AS owner_units,
       SUM(residential_systems)                                     AS systems,
       ROUND(1000.0 * SUM(residential_systems) / SUM(owner_occupied), 1) AS systems_per_1000_owner_units,
       ROUND(100.0 * SUM(residential_systems)
             / SUM(SUM(residential_systems)) OVER (), 1)            AS pct_of_systems,
       ROUND(100.0 * SUM(owner_occupied) / SUM(occupied_units), 1)  AS owner_share_pct
FROM analysis.v_zip_equity
WHERE in_equity_sample
GROUP BY income_quintile
ORDER BY income_quintile;

-- Coverage: share of residential study-population systems that fall in
-- equity-sample ZCTAs (the rest have no ACS match or too few homes).
SELECT ROUND(100.0 * SUM(residential_systems) FILTER (WHERE in_equity_sample)
             / SUM(residential_systems), 1)                         AS pct_systems_in_sample,
       COUNT(*) FILTER (WHERE in_equity_sample)                     AS zctas_in_sample,
       COUNT(*)                                                     AS zctas_iou_served
FROM analysis.v_zip_equity;


-- ---------------------------------------------------------------------
-- F-008  Did the income pattern change after the NBT?
--   Compares applications RECEIVED in two full-year periods, skipping
--   the 2023 deadline rush:
--     NEM 2.0 era = 2021-2022,  NBT era = 2024-2025.
--   Per 1,000 owner-occupied units in each quintile, the quintile's share
--   of the period's systems, and the third-party-owned share among systems
--   whose ownership is recorded (blank third_party_owned excluded, V-041).
-- ---------------------------------------------------------------------
WITH apps AS (
    SELECT d.service_zip,
           CASE WHEN d.app_received_date BETWEEN DATE '2021-01-01' AND DATE '2022-12-31' THEN 'NEM 2.0 era (2021-22)'
                WHEN d.app_received_date BETWEEN DATE '2024-01-01' AND DATE '2025-12-31' THEN 'NBT era (2024-25)'
           END                                         AS period,
           CASE d.third_party_owned WHEN 'Yes' THEN true
                                    WHEN 'No'  THEN false
           END                                         AS is_tpo   -- blank -> NULL (unknown, V-041)
    FROM clean.dgstats_apps d
    WHERE d.in_study_population
      AND d.customer_sector = 'Residential'
      AND d.service_zip IS NOT NULL
),
by_q AS (
    SELECT z.income_quintile, a.period,
           COUNT(*)                                    AS systems,
           COUNT(*) FILTER (WHERE a.is_tpo)            AS tpo_systems,
           COUNT(a.is_tpo)                             AS ownership_known   -- COUNT(col) skips NULLs
    FROM apps a
    JOIN analysis.v_zip_equity z ON z.zcta = a.service_zip
    WHERE z.in_equity_sample AND a.period IS NOT NULL
    GROUP BY z.income_quintile, a.period
),
homes AS (
    SELECT income_quintile, SUM(owner_occupied) AS owner_units
    FROM analysis.v_zip_equity
    WHERE in_equity_sample
    GROUP BY income_quintile
)
SELECT b.period,
       b.income_quintile,
       b.systems,
       ROUND(1000.0 * b.systems / h.owner_units, 2)                         AS systems_per_1000_owner_units,
       ROUND(100.0 * b.systems / SUM(b.systems) OVER (PARTITION BY b.period), 1) AS pct_of_period,
       ROUND(100.0 * b.tpo_systems / NULLIF(b.ownership_known, 0), 1)       AS third_party_owned_pct,
       ROUND(100.0 * (b.systems - b.ownership_known) / b.systems, 1)        AS ownership_blank_pct
FROM by_q b
JOIN homes h USING (income_quintile)
ORDER BY b.period DESC, b.income_quintile;


-- ---------------------------------------------------------------------
-- V-041  Where are third_party_owned values blank?
-- ---------------------------------------------------------------------
SELECT utility,
       CASE WHEN approved_year < 2016 THEN 'before 2016'
            WHEN approved_year < 2023 THEN '2016-2022'
            ELSE '2023 on' END                                          AS approved,
       COUNT(*)                                                         AS systems,
       COUNT(*) FILTER (WHERE COALESCE(third_party_owned, '') = '')     AS blank,
       ROUND(100.0 * COUNT(*) FILTER (WHERE COALESCE(third_party_owned, '') = '') / COUNT(*), 1) AS blank_pct
FROM clean.dgstats_apps
WHERE in_study_population
GROUP BY 1, 2
ORDER BY 1, 2;
