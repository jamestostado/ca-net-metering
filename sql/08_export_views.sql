-- =====================================================================
-- 08_export_views.sql
-- Purpose: Export every analysis view to CSV, for the Python notebooks
--          (iPad) and the Power BI report (which reads CSV extracts; it
--          cannot connect to a database on this Mac without a Windows
--          gateway, see README).
--
-- Run from the repo folder, passing the folder to write to:
--   psql -d nem -v exportdir="/path/to/exports folder" -f sql/08_export_views.sql
--
-- \copy (query) TO 'file' runs the query and writes the result on this
-- computer. Files are overwritten on each run. The exports folder is NOT
-- committed to Git (.gitignore: exports/): anyone can recreate it by
-- running scripts 01-08.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

\cd :exportdir

\copy (SELECT * FROM analysis.v_study_population_summary ORDER BY utility)                 TO 'v_study_population_summary.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_adoption_by_year ORDER BY utility, approved_year)          TO 'v_adoption_by_year.csv'         WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_adoption_detail ORDER BY utility, approved_year)           TO 'v_adoption_detail.csv'          WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_applications_monthly ORDER BY utility, received_month, nem_tariff) TO 'v_applications_monthly.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_reconciliation_2025 ORDER BY utility)                      TO 'v_reconciliation_2025.csv'      WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_nsc_rates ORDER BY utility, rate_month)                    TO 'v_nsc_rates.csv'                WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_zip_equity ORDER BY zcta)                                  TO 'v_zip_equity.csv'               WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_caiso_hourly ORDER BY hour_ending_pt)                      TO 'v_caiso_hourly.csv'             WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_duck_curve ORDER BY year, season, hour_pt)                 TO 'v_duck_curve.csv'               WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_solar_profile ORDER BY location, month, hour_standard_time) TO 'v_solar_profile.csv'           WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_solar_resource_annual ORDER BY location, year)             TO 'v_solar_resource_annual.csv'    WITH (FORMAT csv, HEADER true)

-- Each \copy above prints "COPY n": the rows written. They should equal
-- the row counts printed at the end of 07_views.sql.
\copy (SELECT * FROM analysis.v_retail_price_2025 ORDER BY utility) TO 'v_retail_price_2025.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_nbt_export_rates_2027 ORDER BY utility, month, day_type, hour) TO 'v_nbt_export_rates_2027.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analysis.v_savings_model ORDER BY utility, self_share) TO 'v_savings_model.csv' WITH (FORMAT csv, HEADER true)
