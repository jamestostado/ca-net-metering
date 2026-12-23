-- =====================================================================
-- 06_reconciliation.sql
-- Purpose: Reconcile DGStats against EIA-861: net-metered solar systems
--          and capacity at the end of 2025, by utility.
-- Main query written by J. Tostado (CTE + join); diagnostic queries
-- added to explain the gaps.
--
-- DGStats side: is_solar AND is_active AND approved_year <= 2025;
--               capacity = system_size_ac_kw where size_valid, in MW.
-- EIA side:     2025, CA, technology 'Photovoltaic', sector 'Total',
--               excluding State Adjustment rows; capacity reported in AC
--               by all three utilities (V-026).
-- Known limitation: "active" is status as of DGStats' 2026-10-31 extract,
-- so systems removed during 2026 are not counted as active at end-2025.
--
-- Run:  psql -d nem -f sql/06_reconciliation.sql
-- Results: docs/validation_log.md (V-027, V-028)
-- =====================================================================

\pset pager off


-- ---------------------------------------------------------------------
-- V-027: main reconciliation (J. Tostado)
-- ---------------------------------------------------------------------
WITH dg AS (
    SELECT utility,
           COUNT(*) AS dg_system,
           ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 1) AS dg_mw
    FROM clean.dgstats_apps
    WHERE is_solar AND is_active AND approved_year <= 2025
    GROUP BY utility
),
eia AS (
    SELECT m.utility_code AS utility,
           MAX(e.value) FILTER (WHERE e.measure = 'Installations') AS eia_systems,
           MAX(e.value) FILTER (WHERE e.measure = 'Capacity MW')   AS eia_mw
    FROM clean.eia861_net_metering e
    JOIN clean.utility_map m ON e.utility_number = m.eia_utility_number
    WHERE e.state = 'CA' AND e.technology = 'Photovoltaic'
      AND e.sector = 'Total' AND NOT e.is_state_adjustment
    GROUP BY m.utility_code
)
SELECT dg.utility,
       dg.dg_system,
       eia.eia_systems,
       dg.dg_system - eia.eia_systems                                         AS systems_diff,
       ROUND(100.0 * (dg.dg_system - eia.eia_systems) / eia.eia_systems, 1) AS systems_pct_diff,
       dg.dg_mw,
       eia.eia_mw,
       ROUND(dg.dg_mw - eia.eia_mw, 1)                                        AS mw_diff,
       ROUND(100.0 * (dg.dg_mw - eia.eia_mw) / eia.eia_mw, 1)                AS mw_pct_diff
FROM dg
JOIN eia ON dg.utility = eia.utility
ORDER BY dg.utility;


-- ---------------------------------------------------------------------
-- V-028 diagnostics: candidate explanations for the gaps.
-- Each splits the DGStats side of V-027 into parts that EIA's
-- "net metering" figures might not include.
-- ---------------------------------------------------------------------

-- D1. By NEM tariff: are there DGStats solar systems with no NEM tariff
--     (possibly not net-metered, so outside EIA's net metering counts)?
SELECT utility,
       COALESCE(nem_tariff, '(none)')                                    AS nem_tariff,
       COUNT(*)                                                          AS systems,
       ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 1) AS mw
FROM clean.dgstats_apps
WHERE is_solar AND is_active AND approved_year <= 2025
GROUP BY utility, COALESCE(nem_tariff, '(none)')
ORDER BY utility, systems DESC;

-- D2. By interconnection program: which programs make up each utility's
--     count? (Top 5 per utility, using a window function to rank.)
WITH by_program AS (
    SELECT utility,
           COALESCE(interconnection_program, '(none)')                       AS program,
           COUNT(*)                                                          AS systems,
           ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 1) AS mw
    FROM clean.dgstats_apps
    WHERE is_solar AND is_active AND approved_year <= 2025
    GROUP BY utility, COALESCE(interconnection_program, '(none)')
)
SELECT *
FROM (
    SELECT b.*, ROW_NUMBER() OVER (PARTITION BY utility ORDER BY systems DESC) AS rank_in_utility
    FROM by_program b
) ranked
WHERE rank_in_utility <= 5
ORDER BY utility, rank_in_utility;

-- D3. Large systems: capacity in systems above 1 MW AC. Net metering
--     programs generally cap system size (to verify for California), so
--     large systems could be in DGStats but outside EIA's net metering data.
SELECT utility,
       COUNT(*) FILTER (WHERE system_size_ac_kw > 1000)                           AS systems_over_1mw,
       ROUND(SUM(system_size_ac_kw) FILTER (WHERE system_size_ac_kw > 1000) / 1000, 1) AS mw_over_1mw,
       ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 1)          AS mw_all
FROM clean.dgstats_apps
WHERE is_solar AND is_active AND approved_year <= 2025
GROUP BY utility
ORDER BY utility;
