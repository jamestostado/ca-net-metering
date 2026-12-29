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
