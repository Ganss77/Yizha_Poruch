-- =====================================================================
-- 01_load.sql  |  YizhaPoruch: loading the data and checking row counts
-- Dialect: SQLite (sqliteonline.com). Import: Import -> CSV, "column name (first line)".
-- =====================================================================

-- 2.1. Row count check (must match the README sheet in the xlsx file)
SELECT 'cities' AS tbl, COUNT(*) AS n FROM cities            -- expect 5
UNION ALL SELECT 'couriers',         COUNT(*) FROM couriers          -- 375
UNION ALL SELECT 'customers',        COUNT(*) FROM customers         -- 7,025
UNION ALL SELECT 'marketing_spend',  COUNT(*) FROM marketing_spend   -- 480
UNION ALL SELECT 'new_orders',       COUNT(*) FROM new_orders        -- 300
UNION ALL SELECT 'orders',           COUNT(*) FROM orders            -- 55,078
UNION ALL SELECT 'restaurants',      COUNT(*) FROM restaurants       -- 186
UNION ALL SELECT 'weather_daily',    COUNT(*) FROM weather_daily     -- 3,798
UNION ALL SELECT 'ab_test_sessions', COUNT(*) FROM ab_test_sessions; -- 32,000
-- Answer: all 9 tables are loaded and the row counts match the dataset description.

-- Type check. SQLite has no separate DATE type: dates are stored as text 'YYYY-MM-DD HH:MM:SS',
-- and the DATE() and STRFTIME() functions work with this format.
SELECT typeof(order_datetime), typeof(total_uah), typeof(distance_km), COUNT(*)
FROM orders GROUP BY 1, 2, 3;

-- IMPORTANT for sqliteonline: on import, empty cells can become an empty string '',
-- not NULL. Check:
SELECT SUM(promo_code IS NULL) AS promo_null, SUM(promo_code = '') AS promo_empty_string FROM orders;
-- If promo_empty_string > 0, run this (for every column that has blanks):
-- UPDATE orders SET promo_code = NULL WHERE promo_code = '';
-- Same for: cancel_reason, courier_id, prep_time_min, delivery_time_min, customer_rating (orders);
--             age, gender (customers); order_value_uah (ab_test_sessions).
