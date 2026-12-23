-- =====================================================================
-- 05_clean_rates.sql
-- Purpose: Build clean.nsc_rates (one row per utility per month) from
--          raw.nsc_rates (as scraped).
--
-- Fixes applied:
--   * SCE: month and year are in one field ('July 2026'); year_text is
--     empty for all SCE rows (V-008). Year is parsed from month_text.
--   * Month names come as 'January', 'Jan.', 'Sept' etc.: the first
--     three letters are used.
--   * Rates come as '$0.01825' or '0.05799': '$' removed, converted with
--     clean.to_num() (defined in 05_clean_dgstats.sql; run that first).
--   * Utility names mapped to codes through clean.utility_map.
--   * PG&E's two PDFs overlap (V-007): one row is kept per month,
--     preferring the newer PDF (26AB920). Whether the overlapping values
--     agree is recorded in sources_agree.
--
-- Run:  psql -d nem -f sql/05_clean_rates.sql
-- Safe to re-run: drops and rebuilds the clean table.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

DROP TABLE IF EXISTS clean.nsc_rates;

CREATE TABLE clean.nsc_rates AS
WITH parsed AS (
    -- Step 1: pull month, year and rate out of the text columns
    SELECT
        m.utility_code                                               AS utility,
        INITCAP(LEFT(SUBSTRING(r.month_text FROM '[A-Za-z]+'), 3))   AS month_abbr,   -- 'September 2026' -> 'Sep'
        COALESCE(NULLIF(TRIM(r.year_text), ''),
                 SUBSTRING(r.month_text FROM '[0-9]{4}'))            AS year_txt,     -- SCE: year from month_text
        clean.to_num(REPLACE(r.rate_text, '$', ''))                  AS rate_per_kwh,
        r.source,
        r.month_text, r.year_text, r.rate_text                       -- kept for the failure check
    FROM raw.nsc_rates r
    JOIN clean.utility_map m ON m.rates_utility = r.utility
),
dated AS (
    -- Step 2: build a real date (first day of the month)
    SELECT p.*,
           CASE WHEN month_abbr IN ('Jan','Feb','Mar','Apr','May','Jun',
                                    'Jul','Aug','Sep','Oct','Nov','Dec')
                 AND year_txt ~ '^[0-9]{4}$'
                THEN TO_DATE(month_abbr || ' ' || year_txt, 'Mon YYYY')
           END AS rate_month
    FROM parsed p
),
ranked AS (
    -- Step 3: number the rows within each utility-month.
    -- Window function: ROW_NUMBER() restarts at 1 for every utility+month
    -- (PARTITION BY), in the order given (ORDER BY). Row 1 is kept.
    SELECT d.*,
           ROW_NUMBER() OVER (
               PARTITION BY utility, rate_month
               ORDER BY CASE WHEN source LIKE '26AB920%' THEN 1 ELSE 2 END,  -- newer PG&E PDF first
                        source, rate_per_kwh
           ) AS rn,
           COUNT(*)          OVER (PARTITION BY utility, rate_month) AS n_source_rows,
           -- sources agree if the lowest and highest rate for the month are equal
           -- (COUNT(DISTINCT ...) is not allowed inside a window function)
           MIN(rate_per_kwh) OVER (PARTITION BY utility, rate_month) AS min_rate_in_month,
           MAX(rate_per_kwh) OVER (PARTITION BY utility, rate_month) AS max_rate_in_month
    FROM dated d
    WHERE rate_month IS NOT NULL AND rate_per_kwh IS NOT NULL
)
SELECT utility,
       rate_month,
       rate_per_kwh,
       source,
       n_source_rows,
       (min_rate_in_month = max_rate_in_month) AS sources_agree
FROM ranked
WHERE rn = 1;

ALTER TABLE clean.nsc_rates ADD PRIMARY KEY (utility, rate_month);

COMMENT ON TABLE clean.nsc_rates IS
  'Monthly Net Surplus Compensation rate ($/kWh) by utility. One row per utility-month; PG&E PDF overlap resolved (newer PDF kept).';


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Rows that could not be parsed (should be 0; any rows listed here
--    are dropped from the clean table and need a look)
SELECT r.utility, r.month_text, r.year_text, r.rate_text, r.source
FROM raw.nsc_rates r
JOIN clean.utility_map m ON m.rates_utility = r.utility
WHERE clean.to_num(REPLACE(r.rate_text, '$', '')) IS NULL
   OR INITCAP(LEFT(SUBSTRING(r.month_text FROM '[A-Za-z]+'), 3))
        NOT IN ('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec')
   OR COALESCE(NULLIF(TRIM(r.year_text), ''), SUBSTRING(r.month_text FROM '[0-9]{4}')) IS NULL;

-- b. Coverage by utility: months, date range, months listed twice in raw,
--    and months where the two sources disagree
SELECT utility,
       COUNT(*)                                        AS months,
       MIN(rate_month)                                 AS first_month,
       MAX(rate_month)                                 AS last_month,
       COUNT(*) FILTER (WHERE n_source_rows > 1)       AS months_listed_twice,
       COUNT(*) FILTER (WHERE NOT sources_agree)       AS months_sources_disagree,
       MIN(rate_per_kwh)                               AS min_rate,
       MAX(rate_per_kwh)                               AS max_rate
FROM clean.nsc_rates
GROUP BY utility
ORDER BY utility;

-- c. Period gaps: months missing between each utility's first and last month.
--    generate_series() builds every month that SHOULD exist; LEFT JOIN
--    finds the ones that don't.
WITH bounds AS (
    SELECT utility, MIN(rate_month) AS first_month, MAX(rate_month) AS last_month
    FROM clean.nsc_rates
    GROUP BY utility
),
expected AS (
    SELECT b.utility, gs::date AS rate_month
    FROM bounds b,
         generate_series(b.first_month, b.last_month, interval '1 month') AS gs
)
SELECT e.utility, e.rate_month AS missing_month
FROM expected e
LEFT JOIN clean.nsc_rates c USING (utility, rate_month)
WHERE c.rate_month IS NULL
ORDER BY e.utility, e.rate_month;
