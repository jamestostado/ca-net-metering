-- =====================================================================
-- 02_raw_tables.sql
-- Purpose: Create one raw table per source. Every source column is TEXT,
--          so loads never fail and values are stored exactly as received.
--          Type conversion happens later in the 05_clean_*.sql scripts.
--
-- Column names are the source headers converted to snake_case
-- (e.g. "Cost/Watt" -> cost_per_watt, "Storage Capacity (kWh)" ->
-- storage_capacity_kwh). The full mapping is in docs/data_dictionary.md.
--
-- Run:  psql -d nem -f sql/02_raw_tables.sql
-- Safe to re-run: IF NOT EXISTS skips tables that already exist.
-- To rebuild a table from scratch, DROP it first (see 03_load_raw.sql).
-- =====================================================================


-- ---------------------------------------------------------------------
-- California DGStats: Interconnected Applications (data as of 2026-10-31)
--
-- The download contains several CSV files whose headers DIFFER
-- (see validation log V-004):
--   * some files have a "Location ID" column, some do not
--   * some list Generator 1-11, some only Generator 1-10
--   * "Match Somah Application" / "Received Ca Rebate" appear in
--     different orders
-- This table holds the UNION of all columns (122). Each file is loaded
-- with its own column list in 03_load_raw.sql; columns a file lacks
-- stay NULL.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.dgstats_apps (
    application_id                           text,
    preceding_id                             text,
    superceding_id                           text,
    location_id                              text,
    application_status                       text,
    matched_csi_application_number           text,
    utility                                  text,
    service_city                             text,
    service_zip                              text,
    service_county                           text,
    technology_type                          text,
    system_size_dc                           text,
    system_size_ac                           text,
    storage_capacity_kwh                     text,
    storage_size_kw                          text,
    inverter_size_kw_ac                      text,
    tilt                                     text,
    azimuth                                  text,
    mounting_method                          text,
    tracking                                 text,
    customer_sector                          text,
    app_received_date                        text,
    app_complete_date                        text,
    app_approved_date                        text,
    decommissioned_date                      text,
    self_installer                           text,
    installer_name                           text,
    installer_phone                          text,
    installer_city                           text,
    installer_state                          text,
    installer_zip                            text,
    cslb_number                              text,
    third_party_owned                        text,
    third_party_owned_type                   text,
    third_party_name                         text,
    pace_financed                            text,
    pace_financier                           text,
    electric_vehicle                         text,
    electric_vehicle_count                   text,
    system_output_monitoring                 text,
    system_output_reports_to_vendor          text,
    system_output_monitoring_provider        text,
    total_system_cost                        text,
    itc_cost_basis                           text,
    cost_per_watt                            text,
    interconnection_program                  text,
    nem_tariff                               text,
    vnem_nemv_nemagg                         text,
    nempv_or_nonnempv                        text,
    vnem_id                                  text,
    project_is_vnem_nemv_nemagg              text,
    benefitting_accounts                     text,
    received_ca_rebate                       text,
    match_somah_application                  text,
    incentive_program                        text,
    rebate_amount                            text,
    generator_model_1                        text,
    generator_manufacturer_1                 text,
    generator_quantity_1                     text,
    generator_model_2                        text,
    generator_manufacturer_2                 text,
    generator_quantity_2                     text,
    generator_model_3                        text,
    generator_manufacturer_3                 text,
    generator_quantity_3                     text,
    generator_model_4                        text,
    generator_manufacturer_4                 text,
    generator_quantity_4                     text,
    generator_model_5                        text,
    generator_manufacturer_5                 text,
    generator_quantity_5                     text,
    generator_model_6                        text,
    generator_manufacturer_6                 text,
    generator_quantity_6                     text,
    generator_model_7                        text,
    generator_manufacturer_7                 text,
    generator_quantity_7                     text,
    generator_model_8                        text,
    generator_manufacturer_8                 text,
    generator_quantity_8                     text,
    generator_model_9                        text,
    generator_manufacturer_9                 text,
    generator_quantity_9                     text,
    generator_model_10                       text,
    generator_manufacturer_10                text,
    generator_quantity_10                    text,
    generator_model_11                       text,
    generator_manufacturer_11                text,
    generator_quantity_11                    text,
    inverter_model_1                         text,
    inverter_manufacturer_1                  text,
    inverter_quantity_1                      text,
    inverter_model_2                         text,
    inverter_manufacturer_2                  text,
    inverter_quantity_2                      text,
    inverter_model_3                         text,
    inverter_manufacturer_3                  text,
    inverter_quantity_3                      text,
    inverter_model_4                         text,
    inverter_manufacturer_4                  text,
    inverter_quantity_4                      text,
    inverter_model_5                         text,
    inverter_manufacturer_5                  text,
    inverter_quantity_5                      text,
    inverter_model_6                         text,
    inverter_manufacturer_6                  text,
    inverter_quantity_6                      text,
    inverter_model_7                         text,
    inverter_manufacturer_7                  text,
    inverter_quantity_7                      text,
    inverter_model_8                         text,
    inverter_manufacturer_8                  text,
    inverter_quantity_8                      text,
    inverter_model_9                         text,
    inverter_manufacturer_9                  text,
    inverter_quantity_9                      text,
    inverter_model_10                        text,
    inverter_manufacturer_10                 text,
    inverter_quantity_10                     text,
    inverter_model_11                        text,
    inverter_manufacturer_11                 text,
    inverter_quantity_11                     text,
    -- lineage: which file each row came from, and when it was loaded
    source_file                              text,
    loaded_at                                timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.dgstats_apps IS
  'DGStats Interconnected Applications, as received. Data current as of 2026-10-31. All source columns text.';


-- ---------------------------------------------------------------------
-- Net Surplus Compensation (NSC) rates: SCE, SDG&E, PG&E
-- Stacked from the three scrapes WITHOUT standardizing. Month names,
-- "$" signs, and SCE's "September 2026" rows are fixed in SQL later.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.nsc_rates (
    utility      text,   -- 'SCE', 'SDG&E', 'PG&E' (added when stacking)
    month_text   text,   -- as scraped: 'January', 'Jan.', 'September 2026'
    year_text    text,   -- as scraped: '2026', '', '2024'
    rate_text    text,   -- as scraped: '$0.01825', '0.05799'
    source       text,   -- URL or PDF file name the row came from
    loaded_at    timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.nsc_rates IS
  'Monthly Net Surplus Compensation rates as scraped from SCE, SDG&E, and PG&E. All text.';

-- Raw tables for EIA-861, EIA-930, ACS, NSRDB, NASA POWER, QFER, and
-- Solar Footprints are added on Day 2, once each file's header is checked.


-- ---------------------------------------------------------------------
-- NREL/NLR NSRDB GOES TMY v4.0.0 (tmy-2024), hourly, 5 locations
-- Built by the notebook from 5 single-point CSV downloads (one per
-- location). location, utility, site_lat, site_lon and source_file are
-- added by the notebook; all other columns are the API's own headers.
-- Expected 8,760 rows per location (365 days x 24 hours, no leap day).
-- Times are local standard time (utc=false), no daylight saving.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.nsrdb_tmy (
    location               text,   -- e.g. 'fresno' (added by notebook)
    utility                text,   -- IOU serving that location (added by notebook)
    site_lat               text,   -- NSRDB grid cell actually used
    site_lon               text,
    year                   text,   -- source year TMY drew this month from
    month                  text,
    day                    text,
    hour                   text,
    minute                 text,
    temperature            text,
    alpha                  text,
    aerosol_optical_depth  text,
    asymmetry              text,
    clearsky_dhi           text,
    clearsky_dni           text,
    clearsky_ghi           text,
    cloud_fill_flag        text,
    cloud_type             text,
    dew_point              text,
    dhi                    text,
    dni                    text,
    fill_flag              text,
    ghi                    text,
    ozone                  text,
    relative_humidity      text,
    solar_zenith_angle     text,
    ssa                    text,
    surface_albedo         text,
    pressure               text,
    precipitable_water     text,
    wind_direction         text,
    wind_speed             text,
    source_file            text,   -- raw response file name (added by notebook)
    loaded_at              timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.nsrdb_tmy IS
  'NSRDB GOES TMY v4.0.0 (tmy-2024), hourly typical year for 5 IOU-territory locations. All text, as received.';


-- ---------------------------------------------------------------------
-- EIA-861 Net Metering, utility level (Net_Metering_2025.xlsx,
-- sheet "States- Utility Level"), reshaped wide -> long by
-- analysis/01_convert_eia861.py. One row per utility x technology x
-- measure x sector. Values unchanged ("." = no data, as in the workbook).
-- Includes all states and EIA "State Adjustment" rows (utility 99999).
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.eia861_net_metering (
    year                            text,
    state                           text,
    utility_number                  text,
    utility_name                    text,
    ba_code                         text,
    photovoltaic_capacity_mw_type   text,   -- 'AC' or 'DC': how this utility reports PV capacity
    technology                      text,   -- Photovoltaic, Battery, Wind, Other, All Technologies
    measure                         text,   -- e.g. 'Capacity MW', 'Installations', 'Energy Sold Back MWh'
    sector                          text,   -- Residential, Commercial, Industrial, Transportation, Total
    value                           text,
    source_file                     text,
    loaded_at                       timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.eia861_net_metering IS
  'EIA-861 net metering by utility (2025), long format, all text as in the workbook.';


-- ---------------------------------------------------------------------
-- U.S. Census ACS 5-year estimates, 2020-2024 (API year 2024),
-- by ZIP Code Tabulation Area (ZCTA), all U.S. ZCTAs.
-- Built by the notebook from the Census API. Column names are the ACS
-- variable codes (lower-case); meanings are in docs/data_dictionary.md.
-- Census uses large negative numbers (e.g. -666666666) as "no estimate"
-- codes for medians; these are kept as received and handled in cleaning.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.acs_zcta (
    zcta          text,   -- 5-digit ZCTA code
    name          text,   -- e.g. 'ZCTA5 92407'
    b01003_001e   text,   -- total population
    b19013_001e   text,   -- median household income (inflation-adjusted dollars)
    b19013_001m   text,   -- margin of error for median household income
    b25003_001e   text,   -- occupied housing units
    b25003_002e   text,   -- owner-occupied
    b25003_003e   text,   -- renter-occupied
    b25024_001e   text,   -- housing units (units in structure: total)
    b25024_002e   text,   -- 1-unit, detached
    b03002_001e   text,   -- population (Hispanic/Latino origin by race: total)
    b03002_003e   text,   -- White alone, not Hispanic or Latino
    b03002_004e   text,   -- Black alone, not Hispanic or Latino
    b03002_006e   text,   -- Asian alone, not Hispanic or Latino
    b03002_012e   text,   -- Hispanic or Latino
    acs_year      text,   -- API vintage (2024 = 2020-2024 5-year)
    loaded_at     timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.acs_zcta IS
  'ACS 5-year 2020-2024 by ZCTA (all U.S.), selected income, housing tenure, structure, race/ethnicity variables. All text.';


-- ---------------------------------------------------------------------
-- NASA POWER, regional monthly solar resource, 2011-2022
-- Parameter ALLSKY_SFC_SW_DWN: all-sky surface shortwave downward
-- irradiance, kWh/m^2/day (monthly means, plus annual ANN).
-- Two downloads on a 1-degree grid: west of LA (63 points) and east of
-- LA (20 points). -999 = missing (per file header).
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.nasa_power_monthly (
    region       text,   -- 'west_la' or 'east_la' (from the file loaded)
    parameter    text,
    year         text,
    lat          text,   -- grid cell centre
    lon          text,
    jan text, feb text, mar text, apr text, may text, jun text,
    jul text, aug text, sep text, oct text, nov text, dec text,
    ann          text,   -- annual mean
    source_file  text,
    loaded_at    timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.nasa_power_monthly IS
  'NASA POWER ALLSKY_SFC_SW_DWN monthly means (kWh/m2/day), 2011-2022, 1-degree grid, west and east of LA. All text.';



-- ---------------------------------------------------------------------
-- EIA-930 hourly BALANCE files (all Lower-48 balancing authorities),
-- 2019 and 2025, six-month files.
-- The column layout CHANGED between years (validation log V-023):
--   2019: 44 columns; hydro, solar and wind as single columns
--   2025: 65 columns; hydro split from pumped storage, solar and wind
--         split by "with/without integrated battery storage", plus
--         battery storage, other/unknown storage and geothermal
-- This table holds the UNION (74 columns). Each file is loaded with its
-- own column list; columns a year does not have stay NULL.
-- Column names are shortened from EIA's headers (ng_ = "Net Generation
-- (MW) from"). EIA's 2025 header has a typo, "Solar witho Integrated
-- Battery Storage (Adjusted)", mapped to ng_solar_with_battery_adjusted.
-- Times: "Local Time at End of Hour" and "UTC Time at End of Hour".
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.eia930_balance (
    balancing_authority                      text,
    data_date                                text,
    hour_number                              text,
    local_time_at_end_of_hour                text,
    utc_time_at_end_of_hour                  text,
    demand_forecast_mw                       text,
    demand_mw                                text,
    net_generation_mw                        text,
    total_interchange_mw                     text,
    sum_valid_dibas_mw                       text,
    demand_mw_imputed                        text,
    net_generation_mw_imputed                text,
    total_interchange_mw_imputed             text,
    demand_mw_adjusted                       text,
    net_generation_mw_adjusted               text,
    total_interchange_mw_adjusted            text,
    ng_coal                                  text,
    ng_natural_gas                           text,
    ng_nuclear                               text,
    ng_petroleum                             text,
    ng_hydro_excl_pumped                     text,
    ng_pumped_storage                        text,
    ng_solar_without_battery                 text,
    ng_solar_with_battery                    text,
    ng_wind_without_battery                  text,
    ng_wind_with_battery                     text,
    ng_battery_storage                       text,
    ng_other_energy_storage                  text,
    ng_unknown_energy_storage                text,
    ng_geothermal                            text,
    ng_other_fuel_sources                    text,
    ng_unknown_fuel_sources                  text,
    ng_coal_imputed                          text,
    ng_natural_gas_imputed                   text,
    ng_nuclear_imputed                       text,
    ng_petroleum_imputed                     text,
    ng_hydro_excl_pumped_imputed             text,
    ng_pumped_storage_imputed                text,
    ng_solar_without_battery_imputed         text,
    ng_solar_with_battery_imputed            text,
    ng_wind_without_battery_imputed          text,
    ng_wind_with_battery_imputed             text,
    ng_battery_storage_imputed               text,
    ng_other_energy_storage_imputed          text,
    ng_unknown_energy_storage_imputed        text,
    ng_geothermal_imputed                    text,
    ng_other_fuel_sources_imputed            text,
    ng_unknown_fuel_sources_imputed          text,
    ng_coal_adjusted                         text,
    ng_natural_gas_adjusted                  text,
    ng_nuclear_adjusted                      text,
    ng_petroleum_adjusted                    text,
    ng_hydro_excl_pumped_adjusted            text,
    ng_pumped_storage_adjusted               text,
    ng_solar_without_battery_adjusted        text,
    ng_solar_with_battery_adjusted           text,
    ng_wind_without_battery_adjusted         text,
    ng_wind_with_battery_adjusted            text,
    ng_battery_storage_adjusted              text,
    ng_other_energy_storage_adjusted         text,
    ng_unknown_energy_storage_adjusted       text,
    ng_geothermal_adjusted                   text,
    ng_other_fuel_sources_adjusted           text,
    ng_unknown_fuel_sources_adjusted         text,
    region                                   text,
    ng_hydro_and_pumped                      text,
    ng_solar                                 text,
    ng_wind                                  text,
    ng_hydro_and_pumped_imputed              text,
    ng_solar_imputed                         text,
    ng_wind_imputed                          text,
    ng_hydro_and_pumped_adjusted             text,
    ng_solar_adjusted                        text,
    ng_wind_adjusted                         text,
    source_file                              text,
    loaded_at                                timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.eia930_balance IS
  'EIA-930 hourly balance data, all Lower-48 BAs, 2019 and 2025 (union of two header layouts). All text.';


-- ---------------------------------------------------------------------
-- EIA-861 Sales to Ultimate Customers, 2025 (Sales_Ult_Cust_2025.xlsx,
-- sheet "States"), reshaped wide -> long by
-- analysis/02_convert_eia861_sales.py. One row per utility row x sector x
-- measure. Values unchanged, as text.
-- A utility can have several rows per state: Part and Service Type
-- (Bundled / Energy / Delivery) separate them.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.eia861_sales (
    data_year       text,
    utility_number  text,
    utility_name    text,
    part            text,
    service_type    text,   -- Bundled, Energy, Delivery
    data_type       text,   -- O = observed, I = imputed
    state           text,
    ownership       text,
    ba_code         text,
    sector          text,   -- RESIDENTIAL, COMMERCIAL, INDUSTRIAL, TRANSPORTATION, TOTAL
    measure         text,   -- Revenues, Sales, Customers
    unit            text,   -- Thousand Dollars, Megawatthours, Count
    value           text,
    source_file     text,
    loaded_at       timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.eia861_sales IS
  'EIA-861 2025 sales to ultimate customers by utility row, long format, all text as in the workbook.';


-- ---------------------------------------------------------------------
-- Net Billing Tariff (NBT / Solar Billing Plan) export rates, MIDAS
-- format (SCE and SDG&E CSV files), loaded unchanged.
-- One row per hour (UTC) per rate component for ~20 years.
-- RIN code: 'XX' + utility = generation component (e.g. USCA-XXSC);
--           utility + 'XX' = delivery component (e.g. USCA-SCXX).
-- ValueName (e.g. 'Jan Weekday HS17') = month, day type and hour start
-- in Pacific prevailing time.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.nbt_export_midas (
    rin          text,
    rate_name    text,   -- NBT25, NBT00, ...
    date_start   text,   -- UTC
    time_start   text,   -- UTC
    date_end     text,
    time_end     text,
    day_start    text,
    day_end      text,
    value_name   text,
    value        text,   -- $/kWh exported
    unit         text,
    rate_type    text,
    sector       text,
    source_file  text,
    loaded_at    timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.nbt_export_midas IS
  'NBT export rates (MIDAS CSV) for SCE and SDG&E, hourly UTC rows, all text as received.';


-- PG&E publishes EEC values only as PDF price sheets; extracted by
-- analysis/03_convert_pge_eec_pdf.py (values as printed, without "$").
CREATE TABLE IF NOT EXISTS raw.pge_eec_sheet (
    utility        text,
    rate_name      text,   -- NBT25 = 2025 interconnection application year
    calendar_year  text,
    month          text,   -- Jan ... Dec
    day_type       text,   -- Weekday / Weekend (weekend includes holidays)
    hour           text,   -- 0-23
    component      text,   -- generation ("Energy Produced") / delivery ("Energy Delivered")
    value          text,   -- $/kWh
    source_file    text,
    loaded_at      timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.pge_eec_sheet IS
  'PG&E Solar Billing Plan EEC values extracted from the PDF price sheet. All text.';


-- ---------------------------------------------------------------------
-- PVWatts V8 hourly AC output for a 1 kW DC rooftop system at each study
-- location (analysis/11_fetch_pvwatts.ipynb). hour_index 0 = Jan 1 00:00
-- local STANDARD time (station_tz -8). All text as received.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS raw.pvwatts_hourly (
    location               text,
    utility                text,   -- PG&E / SCE / SDG&E (as in raw.nsrdb_tmy)
    lat                    text,
    lon                    text,
    hour_index             text,   -- 0-8759
    ac_w                   text,   -- AC output in the hour, W (= Wh) per 1 kW DC
    station_tz             text,
    weather_file           text,
    ac_annual_kwh          text,
    capacity_factor        text,
    param_system_capacity  text,
    param_module_type      text,
    param_array_type       text,
    param_tilt             text,
    param_azimuth          text,
    param_losses           text,
    source_file            text,
    loaded_at              timestamptz DEFAULT now()
);

COMMENT ON TABLE raw.pvwatts_hourly IS
  'PVWatts V8 hourly AC output (W per kW DC) by study location, typical year, local standard time. All text.';
