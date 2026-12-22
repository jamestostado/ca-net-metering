-- =====================================================================
-- 03g_load_raw_eia930.sql
-- Purpose: Load EIA-930 six-month BALANCE files (2019 and 2025) into
--          raw.eia930_balance, unchanged.
--
-- Files (as downloaded from the EIA Hourly Electric Grid Monitor):
--   EIA930_BALANCE_2019_Jan_Jun.csv, EIA930_BALANCE_2019_Jul_Dec.csv  (44-column layout)
--   EIA930_BALANCE_2025_Jan_Jun.csv, EIA930_BALANCE_2025_Jul_Dec.csv  (65-column layout)
-- Each \copy lists the columns in that file's own order, so fields map
-- by name (same approach as DGStats, V-004).
--
-- Run from the repo folder:
--   psql -d nem -v eia930dir="/path/to/folder with the 4 files" -f sql/03g_load_raw_eia930.sql
-- Safe to re-run: empties the table first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

\cd :eia930dir

BEGIN;

TRUNCATE raw.eia930_balance;

-- 2019 layout (44 columns)
ALTER TABLE raw.eia930_balance ALTER COLUMN source_file SET DEFAULT 'EIA930_BALANCE_2019_Jan_Jun.csv';
\copy raw.eia930_balance (balancing_authority, data_date, hour_number, local_time_at_end_of_hour, utc_time_at_end_of_hour, demand_forecast_mw, demand_mw, net_generation_mw, total_interchange_mw, sum_valid_dibas_mw, demand_mw_imputed, net_generation_mw_imputed, total_interchange_mw_imputed, demand_mw_adjusted, net_generation_mw_adjusted, total_interchange_mw_adjusted, ng_coal, ng_natural_gas, ng_nuclear, ng_petroleum, ng_hydro_and_pumped, ng_solar, ng_wind, ng_other_fuel_sources, ng_unknown_fuel_sources, ng_coal_imputed, ng_natural_gas_imputed, ng_nuclear_imputed, ng_petroleum_imputed, ng_hydro_and_pumped_imputed, ng_solar_imputed, ng_wind_imputed, ng_other_fuel_sources_imputed, ng_unknown_fuel_sources_imputed, ng_coal_adjusted, ng_natural_gas_adjusted, ng_nuclear_adjusted, ng_petroleum_adjusted, ng_hydro_and_pumped_adjusted, ng_solar_adjusted, ng_wind_adjusted, ng_other_fuel_sources_adjusted, ng_unknown_fuel_sources_adjusted, region) FROM 'EIA930_BALANCE_2019_Jan_Jun.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.eia930_balance ALTER COLUMN source_file SET DEFAULT 'EIA930_BALANCE_2019_Jul_Dec.csv';
\copy raw.eia930_balance (balancing_authority, data_date, hour_number, local_time_at_end_of_hour, utc_time_at_end_of_hour, demand_forecast_mw, demand_mw, net_generation_mw, total_interchange_mw, sum_valid_dibas_mw, demand_mw_imputed, net_generation_mw_imputed, total_interchange_mw_imputed, demand_mw_adjusted, net_generation_mw_adjusted, total_interchange_mw_adjusted, ng_coal, ng_natural_gas, ng_nuclear, ng_petroleum, ng_hydro_and_pumped, ng_solar, ng_wind, ng_other_fuel_sources, ng_unknown_fuel_sources, ng_coal_imputed, ng_natural_gas_imputed, ng_nuclear_imputed, ng_petroleum_imputed, ng_hydro_and_pumped_imputed, ng_solar_imputed, ng_wind_imputed, ng_other_fuel_sources_imputed, ng_unknown_fuel_sources_imputed, ng_coal_adjusted, ng_natural_gas_adjusted, ng_nuclear_adjusted, ng_petroleum_adjusted, ng_hydro_and_pumped_adjusted, ng_solar_adjusted, ng_wind_adjusted, ng_other_fuel_sources_adjusted, ng_unknown_fuel_sources_adjusted, region) FROM 'EIA930_BALANCE_2019_Jul_Dec.csv' WITH (FORMAT csv, HEADER true)

-- 2025 layout (65 columns)
ALTER TABLE raw.eia930_balance ALTER COLUMN source_file SET DEFAULT 'EIA930_BALANCE_2025_Jan_Jun.csv';
\copy raw.eia930_balance (balancing_authority, data_date, hour_number, local_time_at_end_of_hour, utc_time_at_end_of_hour, demand_forecast_mw, demand_mw, net_generation_mw, total_interchange_mw, sum_valid_dibas_mw, demand_mw_imputed, net_generation_mw_imputed, total_interchange_mw_imputed, demand_mw_adjusted, net_generation_mw_adjusted, total_interchange_mw_adjusted, ng_coal, ng_natural_gas, ng_nuclear, ng_petroleum, ng_hydro_excl_pumped, ng_pumped_storage, ng_solar_without_battery, ng_solar_with_battery, ng_wind_without_battery, ng_wind_with_battery, ng_battery_storage, ng_other_energy_storage, ng_unknown_energy_storage, ng_geothermal, ng_other_fuel_sources, ng_unknown_fuel_sources, ng_coal_imputed, ng_natural_gas_imputed, ng_nuclear_imputed, ng_petroleum_imputed, ng_hydro_excl_pumped_imputed, ng_pumped_storage_imputed, ng_solar_without_battery_imputed, ng_solar_with_battery_imputed, ng_wind_without_battery_imputed, ng_wind_with_battery_imputed, ng_battery_storage_imputed, ng_other_energy_storage_imputed, ng_unknown_energy_storage_imputed, ng_geothermal_imputed, ng_other_fuel_sources_imputed, ng_unknown_fuel_sources_imputed, ng_coal_adjusted, ng_natural_gas_adjusted, ng_nuclear_adjusted, ng_petroleum_adjusted, ng_hydro_excl_pumped_adjusted, ng_pumped_storage_adjusted, ng_solar_without_battery_adjusted, ng_solar_with_battery_adjusted, ng_wind_without_battery_adjusted, ng_wind_with_battery_adjusted, ng_battery_storage_adjusted, ng_other_energy_storage_adjusted, ng_unknown_energy_storage_adjusted, ng_geothermal_adjusted, ng_other_fuel_sources_adjusted, ng_unknown_fuel_sources_adjusted, region) FROM 'EIA930_BALANCE_2025_Jan_Jun.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.eia930_balance ALTER COLUMN source_file SET DEFAULT 'EIA930_BALANCE_2025_Jul_Dec.csv';
\copy raw.eia930_balance (balancing_authority, data_date, hour_number, local_time_at_end_of_hour, utc_time_at_end_of_hour, demand_forecast_mw, demand_mw, net_generation_mw, total_interchange_mw, sum_valid_dibas_mw, demand_mw_imputed, net_generation_mw_imputed, total_interchange_mw_imputed, demand_mw_adjusted, net_generation_mw_adjusted, total_interchange_mw_adjusted, ng_coal, ng_natural_gas, ng_nuclear, ng_petroleum, ng_hydro_excl_pumped, ng_pumped_storage, ng_solar_without_battery, ng_solar_with_battery, ng_wind_without_battery, ng_wind_with_battery, ng_battery_storage, ng_other_energy_storage, ng_unknown_energy_storage, ng_geothermal, ng_other_fuel_sources, ng_unknown_fuel_sources, ng_coal_imputed, ng_natural_gas_imputed, ng_nuclear_imputed, ng_petroleum_imputed, ng_hydro_excl_pumped_imputed, ng_pumped_storage_imputed, ng_solar_without_battery_imputed, ng_solar_with_battery_imputed, ng_wind_without_battery_imputed, ng_wind_with_battery_imputed, ng_battery_storage_imputed, ng_other_energy_storage_imputed, ng_unknown_energy_storage_imputed, ng_geothermal_imputed, ng_other_fuel_sources_imputed, ng_unknown_fuel_sources_imputed, ng_coal_adjusted, ng_natural_gas_adjusted, ng_nuclear_adjusted, ng_petroleum_adjusted, ng_hydro_excl_pumped_adjusted, ng_pumped_storage_adjusted, ng_solar_without_battery_adjusted, ng_solar_with_battery_adjusted, ng_wind_without_battery_adjusted, ng_wind_with_battery_adjusted, ng_battery_storage_adjusted, ng_other_energy_storage_adjusted, ng_unknown_energy_storage_adjusted, ng_geothermal_adjusted, ng_other_fuel_sources_adjusted, ng_unknown_fuel_sources_adjusted, region) FROM 'EIA930_BALANCE_2025_Jul_Dec.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.eia930_balance ALTER COLUMN source_file DROP DEFAULT;

COMMIT;

-- Quick check: rows per file (expected = wc -l minus 1 header line),
-- and CAISO rows per file
SELECT source_file,
       COUNT(*)                                            AS rows_loaded,
       COUNT(DISTINCT balancing_authority)                 AS balancing_authorities,
       COUNT(*) FILTER (WHERE balancing_authority = 'CISO') AS caiso_rows
FROM raw.eia930_balance
GROUP BY source_file
ORDER BY source_file;
