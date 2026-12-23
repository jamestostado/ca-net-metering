-- =====================================================================
-- 05_clean_nasa_power.sql
-- Purpose: Build clean.nasa_power_monthly (long format: one row per grid
--          cell per month) from raw.nasa_power_monthly (one row per cell
--          per year, with 12 month columns), and link each of the 5 NSRDB
--          locations to its NASA POWER grid cell.
--
-- Notes:
--   * Values are mean daily all-sky surface irradiance, kWh/m^2/day.
--   * -999 = missing (file header); none were found at load (V-022),
--     but the rule is applied anyway.
--   * Change of plan from V-022: instead of classifying 1-degree cells as
--     "California land", each NSRDB location is linked to the grid cell
--     that contains it (cell centres are at x.5 degrees, so the cell for
--     a point is floor(lat)+0.5, floor(lon)+0.5). This gives year-to-year
--     variation at the same 5 places used for the hourly solar shape.
--
-- Uses clean.to_num(); run after 05_clean_nsrdb.sql (for the locations).
-- Run:  psql -d nem -f sql/05_clean_nasa_power.sql
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

DROP TABLE IF EXISTS clean.nasa_power_monthly;

-- Unpivot: 12 month columns -> 12 rows. The VALUES list pairs each month
-- number with that month's column, and CROSS JOIN LATERAL repeats it for
-- every raw row.
CREATE TABLE clean.nasa_power_monthly AS
SELECT
    r.region,
    clean.to_num(r.lat)                         AS lat,
    clean.to_num(r.lon)                         AS lon,
    clean.to_num(r.year)::int                   AS year,
    v.month,
    CASE WHEN clean.to_num(v.val) = -999 THEN NULL
         ELSE clean.to_num(v.val) END           AS ghi_kwh_m2_day,
    r.source_file
FROM raw.nasa_power_monthly r
CROSS JOIN LATERAL (VALUES
    (1, r.jan), (2, r.feb), (3, r.mar), (4, r.apr), (5, r.may), (6, r.jun),
    (7, r.jul), (8, r.aug), (9, r.sep), (10, r.oct), (11, r.nov), (12, r.dec)
) AS v(month, val);

ALTER TABLE clean.nasa_power_monthly ADD PRIMARY KEY (lat, lon, year, month);

COMMENT ON TABLE clean.nasa_power_monthly IS
  'NASA POWER mean daily all-sky surface irradiance (kWh/m2/day) by 1-degree cell and month, 2011-2022.';


-- Link each NSRDB location to the NASA POWER cell that contains it
DROP TABLE IF EXISTS clean.location_nasa_cell;

CREATE TABLE clean.location_nasa_cell AS
SELECT DISTINCT
    n.location,
    n.utility,
    n.site_lat,
    n.site_lon,
    FLOOR(n.site_lat) + 0.5 AS cell_lat,
    FLOOR(n.site_lon) + 0.5 AS cell_lon
FROM clean.nsrdb_tmy n;

ALTER TABLE clean.location_nasa_cell ADD PRIMARY KEY (location);


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Rows: raw rows x 12 months (expected 996 x 12 = 11,952)
SELECT (SELECT COUNT(*) FROM raw.nasa_power_monthly) * 12 AS expected_rows,
       (SELECT COUNT(*) FROM clean.nasa_power_monthly)     AS clean_rows,
       (SELECT COUNT(*) FROM clean.nasa_power_monthly WHERE ghi_kwh_m2_day IS NULL) AS missing_values;

-- b. Range check: monthly mean daily irradiance should fall roughly
--    between 0 and ~10 kWh/m^2/day
SELECT MIN(ghi_kwh_m2_day) AS min_value, MAX(ghi_kwh_m2_day) AS max_value,
       COUNT(*) FILTER (WHERE ghi_kwh_m2_day < 0 OR ghi_kwh_m2_day > 10) AS out_of_range
FROM clean.nasa_power_monthly;

-- c. Every location found its cell, with 12 years x 12 months of data
SELECT l.location, l.cell_lat, l.cell_lon,
       COUNT(p.*)                        AS months_of_data,
       ROUND(AVG(p.ghi_kwh_m2_day), 2)   AS avg_kwh_m2_day
FROM clean.location_nasa_cell l
LEFT JOIN clean.nasa_power_monthly p
  ON p.lat = l.cell_lat AND p.lon = l.cell_lon
GROUP BY l.location, l.cell_lat, l.cell_lon
ORDER BY l.location;
