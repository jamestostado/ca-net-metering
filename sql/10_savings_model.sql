-- =====================================================================
-- 10_savings_model.sql
-- F-003  Typical-household savings: no solar vs NEM 2.0 vs NBT,
--        model year 2027 (J. Tostado, 2026-12-29)
--
-- Illustrative, one typical household per utility:
--   - System: median DC size of residential study-population systems
--     approved 2023-2025 (F-002).
--   - Usage: equal to the system's annual output (sizing decision).
--   - Production: PVWatts V8 hourly output per kW DC, averaged over the
--     utility's study locations, on the 2027 clock (V-040).
--   - Retail price: 2025 bundled residential average $/kWh (EIA-861).
--   - NEM 2.0 export credit: retail price minus non-bypassable charges
--     ($0.0265/kWh, SCE NEM 2.0 bill guide, June 2026).
--   - NBT export credit: hourly NBT25 rates for 2027.
--   - Self-consumption share: 50% central, 30% and 70% sensitivity cases.
--   - Installed cost: $3.60/W (LBNL 2025 median, host-owned residential);
--     no federal tax credit (25D ended for expenditures after 2025).
-- Not modeled: TOU retail rates, fixed charges, batteries, the NBT
-- export adder for PG&E/SCE, panel degradation, rate escalation.
--
-- Run: psql -d nem -P pager=off -f sql/10_savings_model.sql
-- =====================================================================

WITH params AS (                                   -- 1. fixed inputs
    SELECT 0.0265::numeric AS nem2_nbc_usd_per_kwh,  -- NEM 2.0 non-bypassable charges (SCE bill guide)
           3.60::numeric   AS cost_usd_per_w         -- LBNL 2025 median, host-owned residential
),
size AS (                                          -- 2. typical system per utility (F-002)
    SELECT utility,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY system_size_dc_kw)::numeric AS kw_dc
    FROM clean.dgstats_apps
    WHERE in_study_population
      AND size_valid
      AND customer_sector = 'Residential'
      AND approved_year BETWEEN 2023 AND 2025
    GROUP BY utility
),
prod AS (                                          -- 3. hourly kWh for that system
    SELECT p.utility, p.hour_index, p.month, p.day_type, p.hour,
           AVG(p.ac_kwh_per_kw) * s.kw_dc AS kwh  -- average the utility's locations, scale to size
    FROM clean.pvwatts_hourly p
    JOIN size s ON s.utility = p.utility
    GROUP BY p.utility, p.hour_index, p.month, p.day_type, p.hour, s.kw_dc
),
cases AS (                                         -- 4. self-consumption sensitivity
    SELECT * FROM (VALUES (0.3), (0.5), (0.7)) AS c(self_share)
),
annual AS (                                        -- 5. yearly totals per utility and case (J. Tostado)
    SELECT pr.utility, c.self_share,
           SUM(pr.kwh)                                                       AS production_kwh,
           SUM(pr.kwh * c.self_share)                                        AS self_kwh,
           SUM(pr.kwh - (pr.kwh * c.self_share))                             AS export_kwh,
           SUM((pr.kwh - (pr.kwh * c.self_share)) * e.total_usd_per_kwh)     AS nbt_export_credit_usd
    FROM prod pr
    CROSS JOIN cases c
    JOIN clean.nbt_export_rates e
      ON e.utility = pr.utility AND e.month = pr.month AND e.day_type = pr.day_type
     AND e.hour = pr.hour AND e.rate_name = 'NBT25' AND e.calendar_year = 2027
    GROUP BY pr.utility, c.self_share
)
SELECT a.utility, a.self_share,                    -- 6. bills, savings, payback
       ROUND(s.kw_dc, 2)                                               AS kw_dc,
       ROUND(a.production_kwh)                                         AS annual_kwh,
       ROUND(a.production_kwh * r.avg_price_usd_per_kwh)               AS bill_no_solar_usd,
       ROUND(a.self_kwh * r.avg_price_usd_per_kwh
           + a.export_kwh * (r.avg_price_usd_per_kwh - p.nem2_nbc_usd_per_kwh)) AS savings_nem2_usd,
       ROUND(a.self_kwh * r.avg_price_usd_per_kwh
           + a.nbt_export_credit_usd)                                  AS savings_nbt_usd,
       ROUND(a.nbt_export_credit_usd / a.export_kwh, 4)                AS nbt_avg_export_usd_per_kwh,
       ROUND(s.kw_dc * 1000 * p.cost_usd_per_w
           / (a.self_kwh * r.avg_price_usd_per_kwh
              + a.export_kwh * (r.avg_price_usd_per_kwh - p.nem2_nbc_usd_per_kwh)), 1) AS payback_nem2_years,
       ROUND(s.kw_dc * 1000 * p.cost_usd_per_w
           / (a.self_kwh * r.avg_price_usd_per_kwh
              + a.nbt_export_credit_usd), 1)                           AS payback_nbt_years
FROM annual a
JOIN size s                    USING (utility)
JOIN clean.retail_price_2025 r USING (utility)
CROSS JOIN params p
ORDER BY a.utility, a.self_share;
