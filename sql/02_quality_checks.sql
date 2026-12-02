-- =====================================================================
-- 02_quality_checks.sql  |  Data quality checks (task 2.3)
-- =====================================================================

-- ---------- 1. NULLs per column: orders ----------
SELECT
  COUNT(*) - COUNT(order_id)          AS order_id_nulls,
  COUNT(*) - COUNT(customer_id)       AS customer_id_nulls,
  COUNT(*) - COUNT(restaurant_id)     AS restaurant_id_nulls,
  COUNT(*) - COUNT(courier_id)        AS courier_id_nulls,       -- 344: normal, cancelled orders with reason courier_not_found
  COUNT(*) - COUNT(promo_code)        AS promo_code_nulls,       -- 44,091: normal, orders without a promo code
  COUNT(*) - COUNT(cancel_reason)     AS cancel_reason_nulls,    -- 52,829 = number of delivered orders: normal
  COUNT(*) - COUNT(prep_time_min)     AS prep_time_nulls,        -- 2,249 = number of cancelled orders: normal
  COUNT(*) - COUNT(delivery_time_min) AS delivery_time_nulls,    -- 2,249 = cancelled orders: normal
  COUNT(*) - COUNT(customer_rating)   AS rating_nulls            -- 31,447: not every customer leaves a rating, normal
FROM orders;
-- Conclusion: every NULL in orders is explained by business logic, nothing to fix.

-- ---------- 1b. NULLs per column: customers ----------
SELECT
  COUNT(*) - COUNT(age)    AS age_nulls,      -- 382: a problem, but not critical (age is only needed for ML)
  COUNT(*) - COUNT(gender) AS gender_nulls    -- 563: replaced with 'unknown'
FROM customers;

-- Do the NULLs match the cancelled status?
SELECT status, COUNT(*) AS n, SUM(delivery_time_min IS NULL) AS no_time, SUM(courier_id IS NULL) AS no_courier
FROM orders GROUP BY status;

-- ---------- 2. Duplicate keys ----------
SELECT COUNT(*) AS dup_order_ids FROM (SELECT order_id FROM orders GROUP BY order_id HAVING COUNT(*) > 1);
-- Answer: 140 order_id values are duplicated (55,078 rows -> 54,938 unique).
SELECT COUNT(*) AS dup_customer_ids FROM (SELECT customer_id FROM customers GROUP BY customer_id HAVING COUNT(*) > 1);
-- Answer: 25 customer_id values are duplicated (7,025 -> 7,000 unique).
-- All these duplicates are full copies (all columns match), so ROW_NUMBER() ... rn = 1 is safe.

-- ---------- 3. Value ranges ----------
SELECT MIN(order_datetime) AS min_dt, MAX(order_datetime) AS max_dt,
       MIN(subtotal_uah) AS min_sub, MAX(subtotal_uah) AS max_sub,
       MIN(distance_km) AS min_dist, MAX(distance_km) AS max_dist,
       MIN(delivery_time_min) AS min_dtime, MAX(delivery_time_min) AS max_dtime,
       MIN(discount_uah) AS min_disc, MAX(discount_uah) AS max_disc
FROM orders;
-- The period 2024-01-01 .. 2025-12-31 is correct. Anomalies: distance 0..392 km, delivery_time -30..890 min, discount down to -150.
SELECT MIN(age) AS min_age, MAX(age) AS max_age, MIN(signup_date) AS min_signup, MAX(signup_date) AS max_signup FROM customers;
-- age 0..150: there are impossible values.

-- Count of impossible values by the rules from the task
SELECT
  SUM(distance_km = 0)                       AS dist_zero,      -- 12
  SUM(distance_km > 50)                      AS dist_gt50,      -- 8
  SUM(delivery_time_min < 0)                 AS dtime_negative, -- 4
  SUM(delivery_time_min > 300)               AS dtime_gt300,    -- 15
  SUM(discount_uah < 0)                      AS discount_negative -- 6
FROM orders;
SELECT SUM(age < 16) AS age_lt16, SUM(age > 90) AS age_gt90 FROM customers;  -- 3 and 3 (0, 2, 7 / 99, 120, 150)

-- ---------- 4. Unique values of text fields ----------
SELECT payment_method, COUNT(*) AS n FROM orders GROUP BY payment_method ORDER BY n DESC;
-- 16 spelling variants (card/CARD/Card, apple_pay/Apple_pay/APPLE_PAY, ...) instead of 4 values (197 values also have extra spaces, 34 such values in customers.city).
SELECT city, COUNT(*) AS n FROM customers GROUP BY city ORDER BY n DESC;
-- 18 variants instead of 5 cities: Kyiv/KYIV/Kiev/kyiv, Odesa/Odessa/odesa, Lviv/Lvov/lviv, Kharkiv/Kharkov/kharkiv, Dnipro/Dnepr/dnipro.
SELECT gender, COUNT(*) FROM customers GROUP BY gender;

-- ---------- 5. Orders without weather ----------
SELECT COUNT(*) AS orders_without_weather
FROM orders o
JOIN restaurants r        ON r.restaurant_id = o.restaurant_id
LEFT JOIN weather_daily w ON w.city = r.city AND w.date = DATE(o.order_datetime)
WHERE w.date IS NULL;
-- Answer: 163 orders (Lviv 64, Kharkiv 44, Dnipro 32, Odesa 23). weather_daily is missing some days.

-- ---------- 6. Inconsistent total_uah ----------
SELECT COUNT(*) AS total_mismatch
FROM orders
WHERE ABS(total_uah - (subtotal_uah - discount_uah + delivery_fee_uah)) > 0.01;
-- Answer: 6 rows, and all of them have a negative discount (the sign of the discount is flipped).
-- So total was calculated with the absolute value of the discount, hence the fix: discount_clean = ABS(discount_uah).

-- ---------- Referential integrity (orphans) ----------
SELECT COUNT(*) AS orders_no_restaurant FROM orders o LEFT JOIN restaurants r USING (restaurant_id) WHERE r.restaurant_id IS NULL; -- 0
SELECT COUNT(*) AS orders_no_customer   FROM orders o LEFT JOIN customers c  USING (customer_id)   WHERE c.customer_id   IS NULL; -- 0
SELECT COUNT(*) AS orders_no_courier    FROM orders o LEFT JOIN couriers c   USING (courier_id)    WHERE o.courier_id IS NOT NULL AND c.courier_id IS NULL; -- 0
