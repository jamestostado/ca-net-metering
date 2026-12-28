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
