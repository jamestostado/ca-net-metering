-- =====================================================================
-- 05_clean_eia861_sales.sql
-- Purpose: Build clean.eia861_sales (typed, long) and
--          clean.retail_price_2025 (average residential price and use for
--          PG&E, SCE, SDG&E), from raw.eia861_sales.
--
-- Method: average price = revenue / sales, from BUNDLED rows only.
-- In California, customers served by a community choice aggregator (CCA)
-- appear in separate "Delivery" rows that carry delivery charges only;
-- including them would understate the price. This is an average across
-- all bundled residential customers and all rate plans, not the specific
-- time-of-use rate an NBT customer must take (simplification, documented
-- in docs/methods.md).
--
-- Uses clean.to_num() and clean.utility_map (05_clean_dgstats.sql).
-- Run:  psql -d nem -f sql/05_clean_eia861_sales.sql
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

DROP TABLE IF EXISTS clean.eia861_sales CASCADE;

CREATE TABLE clean.eia861_sales AS
SELECT
    clean.to_num(data_year)::int                  AS data_year,
    TRIM(utility_number)                          AS utility_number,
    TRIM(utility_name)                            AS utility_name,
    TRIM(part)                                    AS part,
    TRIM(service_type)                            AS service_type,
    TRIM(data_type)                               AS data_type,
    TRIM(state)                                   AS state,
    TRIM(ownership)                               AS ownership,
    -- EIA placeholder "utilities": 99999 = state adjustment, 88888 = identity
    -- withheld (e.g. TX retail power marketers). Not real utilities, and
    -- they repeat within a state (V-034).
    (TRIM(utility_number) IN ('88888', '99999'))  AS is_placeholder,
    COALESCE(NULLIF(TRIM(ba_code), ''), '(none)') AS ba_code,
    INITCAP(TRIM(sector))                         AS sector,     -- 'Residential', ...
    TRIM(measure)                                 AS measure,
    TRIM(unit)                                    AS unit,
    clean.to_num(value)                           AS value,
    (TRIM(value) = '.')                           AS value_was_no_data,
    source_file
FROM raw.eia861_sales
WHERE NULLIF(TRIM(utility_number), '') IS NOT NULL
  AND NULLIF(TRIM(state), '') IS NOT NULL;

-- Grain for real utilities. A PARTIAL unique index enforces the key only
-- on rows that meet the WHERE condition: placeholder rows (88888, 99999)
-- can repeat, real utilities cannot (V-034).
CREATE UNIQUE INDEX eia861_sales_grain
    ON clean.eia861_sales (data_year, state, utility_number, part, service_type, ba_code, sector, measure)
    WHERE NOT is_placeholder;

COMMENT ON TABLE clean.eia861_sales IS
  'EIA-861 2025 sales to ultimate customers, long format, typed.';


-- Average residential price and use, 2025, PG&E / SCE / SDG&E (bundled)
DROP TABLE IF EXISTS clean.retail_price_2025;

CREATE TABLE clean.retail_price_2025 AS
WITH bundled AS (
    SELECT m.utility_code AS utility,
           SUM(s.value) FILTER (WHERE s.measure = 'Revenues')  AS revenue_thousand_usd,
           SUM(s.value) FILTER (WHERE s.measure = 'Sales')     AS sales_mwh,
           SUM(s.value) FILTER (WHERE s.measure = 'Customers') AS customers
    FROM clean.eia861_sales s
    JOIN clean.utility_map m ON m.eia_utility_number = s.utility_number
    WHERE s.state = 'CA' AND s.sector = 'Residential' AND s.service_type = 'Bundled'
    GROUP BY m.utility_code
)
SELECT utility,
       revenue_thousand_usd,
       sales_mwh,
       customers,
       ROUND(revenue_thousand_usd * 1000 / NULLIF(sales_mwh * 1000, 0), 4) AS avg_price_usd_per_kwh,
       ROUND(sales_mwh * 1000 / NULLIF(customers, 0) / 12, 0)              AS avg_monthly_kwh_per_customer
FROM bundled;

ALTER TABLE clean.retail_price_2025 ADD PRIMARY KEY (utility);

COMMENT ON TABLE clean.retail_price_2025 IS
  'Average 2025 residential price ($/kWh) and monthly use (kWh) for bundled customers of PG&E, SCE, SDG&E (EIA-861).';


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Rows raw vs clean; conversion failures (expected 0)
SELECT (SELECT COUNT(*) FROM raw.eia861_sales)   AS raw_rows,
       (SELECT COUNT(*) FROM clean.eia861_sales) AS clean_rows,
       COUNT(*) FILTER (WHERE is_placeholder)    AS placeholder_rows,
       COUNT(*) FILTER (WHERE value IS NULL AND NOT value_was_no_data) AS failed_values
FROM clean.eia861_sales;

-- b. Residential rows for the three utilities, by service type: shows
--    why bundled-only matters (Delivery rows = CCA customers)
SELECT m.utility_code, s.part, s.service_type,
       MAX(s.value) FILTER (WHERE s.measure = 'Customers') AS customers,
       MAX(s.value) FILTER (WHERE s.measure = 'Sales')     AS sales_mwh,
       ROUND(MAX(s.value) FILTER (WHERE s.measure = 'Revenues') * 1000
           / NULLIF(MAX(s.value) FILTER (WHERE s.measure = 'Sales') * 1000, 0), 4) AS usd_per_kwh
FROM clean.eia861_sales s
JOIN clean.utility_map m ON m.eia_utility_number = s.utility_number
WHERE s.state = 'CA' AND s.sector = 'Residential'
GROUP BY m.utility_code, s.part, s.service_type
ORDER BY m.utility_code, s.part, s.service_type;

-- c. The result used by the savings model
SELECT * FROM clean.retail_price_2025 ORDER BY utility;
