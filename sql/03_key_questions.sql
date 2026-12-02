-- =====================================================================
-- 03_key_questions.sql  |  Cleaning CTEs (2.4), analysis queries (2.5-2.19) and final answers to key questions KQ1-KQ7 (2.20).
-- =====================================================================

-- 2.4. orders_clean: deduplication + city + date + text/discount sign fixes + filter for impossible values.
-- This block is copied to the top of every following query.
WITH dedup AS (
  SELECT *,
         ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*,
         r.city,
         r.cuisine,
         r.commission_rate,
         DATE(d.order_datetime)                AS order_date,
         LOWER(TRIM(d.payment_method))         AS payment_clean,
         ABS(d.discount_uah)                   AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah)
         END                                   AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END
         END                                   AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1                                   -- removed 140 duplicates
    AND d.distance_km > 0 AND d.distance_km <= 50  -- removed 20 impossible distances
    AND (d.delivery_time_min IS NULL               -- keep NULL: these are cancelled orders
         OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))  -- removed 19 impossible delivery times
)
SELECT COUNT(*) AS rows_after_clean FROM orders_clean;
-- Answer: 55,078 rows before, 54,899 after (-140 duplicates, -39 impossible values).

-- customers_clean: no duplicates, city names fixed
WITH customers_clean AS (
  SELECT customer_id, signup_date, age, COALESCE(gender, 'unknown') AS gender,
         acquisition_channel, device_os, loyalty_member,
         CASE
           WHEN LOWER(TRIM(city)) IN ('kyiv', 'kiev')                    THEN 'Kyiv'
           WHEN LOWER(TRIM(city)) IN ('odesa', 'odessa')                 THEN 'Odesa'
           WHEN LOWER(TRIM(city)) IN ('lviv', 'lvov')                    THEN 'Lviv'
           WHEN LOWER(TRIM(city)) IN ('kharkiv', 'kharkov')              THEN 'Kharkiv'
           WHEN LOWER(TRIM(city)) IN ('dnipro', 'dnepr')                 THEN 'Dnipro'
         END AS city,
         CASE WHEN age < 16 OR age > 90 THEN NULL ELSE age END AS age_clean,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY signup_date) AS rn
  FROM customers
)
SELECT COUNT(*) AS customers_after_clean, COUNT(DISTINCT city) AS n_cities
FROM customers_clean WHERE rn = 1;
-- Answer: 7,025 rows before, 7,000 after, exactly 5 cities.


-- =====================================================================
-- 2.5. KPIs by year (delivered orders for revenue; active customers = distinct customer_id with a delivered order)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT STRFTIME('%Y', order_date) AS year,
       COUNT(*) AS all_orders,
       SUM(status = 'delivered') AS delivered,
       ROUND(100.0 * SUM(status = 'cancelled') / COUNT(*), 2) AS cancel_rate_pct,
       ROUND(SUM(CASE WHEN status = 'delivered' THEN total_uah END)) AS gmv,
       ROUND(SUM(CASE WHEN status = 'delivered' THEN total_uah END) * 1.0 / SUM(status = 'delivered'), 1) AS aov,
       ROUND(SUM(platform_revenue)) AS platform_revenue,
       COUNT(DISTINCT CASE WHEN status = 'delivered' THEN customer_id END) AS active_customers
FROM orders_clean
GROUP BY 1
ORDER BY 1;
-- Answer: 2024 -> 2025: GMV 12.11 -> 19.48 million UAH; delivered orders 20,172 -> 32,483;
-- cancel rate 4.38% -> 3.90%; AOV almost unchanged (600.5 -> 599.7 UAH); platform revenue 2.56 -> 4.12 million UAH;
-- active customers 3,184 -> 4,497.


-- =====================================================================
-- 2.5b. Business growth, 2025 vs 2024, %
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
, yearly AS (
  SELECT STRFTIME('%Y', order_date) AS year,
         COUNT(*) AS all_orders,
         SUM(status = 'delivered') AS delivered,
         SUM(CASE WHEN status = 'delivered' THEN total_uah END) AS gmv,
         SUM(platform_revenue) AS platform_revenue,
         COUNT(DISTINCT CASE WHEN status = 'delivered' THEN customer_id END) AS active_customers
  FROM orders_clean GROUP BY 1
)
SELECT ROUND(100.0 * (b.all_orders - a.all_orders) / a.all_orders, 1)                AS orders_growth_pct,
       ROUND(100.0 * (b.delivered - a.delivered) / a.delivered, 1)                   AS delivered_growth_pct,
       ROUND(100.0 * (b.gmv - a.gmv) / a.gmv, 1)                                     AS gmv_growth_pct,
       ROUND(100.0 * ((b.gmv/b.delivered) - (a.gmv/a.delivered)) / (a.gmv/a.delivered), 1) AS aov_growth_pct,
       ROUND(100.0 * (b.platform_revenue - a.platform_revenue) / a.platform_revenue, 1) AS revenue_growth_pct,
       ROUND(100.0 * (b.active_customers - a.active_customers) / a.active_customers, 1) AS active_cust_growth_pct
FROM yearly a JOIN yearly b ON a.year = '2024' AND b.year = '2025';
-- Answer: GMV +60.8%, delivered orders +61.0%, platform revenue +61.0%, active customers +41.2%, AOV -0.1%.
-- Conclusion: growth comes from order volume, not from basket size; orders grew faster than customers (more orders per customer).


-- =====================================================================
-- 2.6. Monthly dynamics (KQ1: orders, revenue, average order value, seasonality)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT STRFTIME('%Y-%m', order_date) AS month,
       COUNT(*) AS all_orders,
       SUM(status = 'delivered') AS delivered,
       ROUND(100.0 * SUM(status = 'cancelled') / COUNT(*), 2) AS cancel_rate_pct,
       ROUND(SUM(CASE WHEN status = 'delivered' THEN total_uah END)) AS gmv,
       ROUND(SUM(CASE WHEN status = 'delivered' THEN total_uah END) * 1.0 / SUM(status = 'delivered'), 1) AS aov,
       ROUND(SUM(platform_revenue)) AS platform_revenue
FROM orders_clean
GROUP BY 1
ORDER BY 1;
-- Answer: most orders in 2025-12 (4,067), fewest in 2024-01 (1,292); within 2025 the low is July (2,283),
-- then growth up to December; AOV is stable (about 585-625 UAH) and does not depend on season.
-- Seasonality: peak in October-January, dip in June-July (2025: 2,819 in January -> 2,283 in July -> 4,067 in December).
-- Caution: 2024 shows continuous growth (the customer base is growing), so seasonality is best seen in 2025.


-- =====================================================================
-- 2.7a. Cities: GMV, platform revenue, AOV, orders per 1,000 residents
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT o.city,
       SUM(o.status = 'delivered') AS delivered,
       ROUND(SUM(CASE WHEN o.status = 'delivered' THEN o.total_uah END)) AS gmv,
       ROUND(SUM(o.platform_revenue)) AS platform_revenue,
       ROUND(SUM(CASE WHEN o.status = 'delivered' THEN o.total_uah END) * 1.0 / SUM(o.status = 'delivered'), 1) AS aov,
       c.population_k,
       ROUND(SUM(o.status = 'delivered') * 1.0 / c.population_k, 1) AS orders_per_1000_residents,
       ROUND(100.0 * SUM(o.platform_revenue) / (SELECT SUM(platform_revenue) FROM orders_clean), 1) AS revenue_share_pct
FROM orders_clean o
JOIN cities c ON c.city = o.city
GROUP BY o.city, c.population_k
ORDER BY platform_revenue DESC;
-- Answer: Kyiv gives 40.9% of platform revenue (2.73 million UAH) while having 37.6% of restaurants (70 of 186).
-- Orders per 1,000 residents are highest in Lviv (13.5) and lowest in Kharkiv (5.1); the highest AOV is in Dnipro (656 UAH).


-- =====================================================================
-- 2.7b. Cuisines (only cuisines with more than 1,000 delivered orders)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT cuisine,
       SUM(status = 'delivered') AS delivered,
       ROUND(SUM(CASE WHEN status = 'delivered' THEN total_uah END)) AS gmv,
       ROUND(SUM(platform_revenue)) AS platform_revenue,
       ROUND(SUM(CASE WHEN status = 'delivered' THEN total_uah END) * 1.0 / SUM(status = 'delivered'), 1) AS aov
FROM orders_clean
GROUP BY cuisine
HAVING SUM(status = 'delivered') > 1000
ORDER BY platform_revenue DESC;
-- Answer: the highest platform revenue is Pizza (1.50 million UAH) and Sushi (1.50 million UAH); Sushi has the highest turnover
-- (7.68 million UAH GMV) and an AOV of 807 UAH. All 9 cuisines pass the HAVING > 1,000 threshold (smallest: Coffee, 1,475 orders).


-- =====================================================================
-- 2.8. Duplicate trap after JOIN: raw customers vs customers_clean (rn = 1 keeps one row per customer)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
customers_clean AS (
  SELECT customer_id, signup_date, age, COALESCE(gender,'unknown') AS gender, acquisition_channel, device_os, loyalty_member,
         CASE WHEN LOWER(TRIM(city)) IN ('kyiv','kiev') THEN 'Kyiv' WHEN LOWER(TRIM(city)) IN ('odesa','odessa') THEN 'Odesa'
              WHEN LOWER(TRIM(city)) IN ('lviv','lvov') THEN 'Lviv' WHEN LOWER(TRIM(city)) IN ('kharkiv','kharkov') THEN 'Kharkiv'
              WHEN LOWER(TRIM(city)) IN ('dnipro','dnepr') THEN 'Dnipro' END AS city,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY signup_date) AS rn
  FROM customers
)
SELECT
  (SELECT COUNT(*) FROM orders_clean)                                              AS orders_clean_rows,
  (SELECT COUNT(*) FROM orders_clean o JOIN customers c ON c.customer_id = o.customer_id) AS after_join_raw_customers,
  (SELECT COUNT(*) FROM orders_clean o JOIN customers_clean c ON c.customer_id = o.customer_id AND c.rn = 1) AS after_join_customers_clean;
-- Answer: orders_clean = 54,899 rows; after JOIN with raw customers = 55,094 (+195); after JOIN with customers_clean = 54,899.
-- Reason: 25 customer_id values are duplicated in raw customers, so each of their orders is duplicated (a many-to-one JOIN became many-to-many).
-- This would inflate GMV and order counts. Check after every JOIN: COUNT(*) before and after.


-- =====================================================================
-- 2.9. INNER vs LEFT JOIN with weather
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT 'INNER JOIN' AS join_type, COUNT(*) AS orders, SUM(o.status='delivered') AS delivered,
       ROUND(SUM(CASE WHEN o.status='delivered' THEN o.total_uah END)) AS gmv
FROM orders_clean o JOIN weather_daily w ON w.city = o.city AND w.date = o.order_date
UNION ALL
SELECT 'LEFT JOIN', COUNT(*), SUM(o.status='delivered'),
       ROUND(SUM(CASE WHEN o.status='delivered' THEN o.total_uah END))
FROM orders_clean o LEFT JOIN weather_daily w ON w.city = o.city AND w.date = o.order_date;
-- Answer: INNER JOIN loses 163 orders (156 delivered, 91,406 UAH of GMV: 31.50 million vs 31.59 million); LEFT JOIN keeps all 54,899.
-- LEFT JOIN is correct for GMV: missing weather for a day does not mean the order did not happen. Weather only adds an attribute.


-- =====================================================================
-- 2.10a. Delivery time and late share: weather x vehicle (4 x 3 table + 'unknown': 4 couriers have an empty vehicle_type)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT w.condition, COALESCE(cr.vehicle_type,'unknown') AS vehicle_type, COUNT(*) AS delivered,
       ROUND(AVG(o.delivery_time_min),1) AS avg_delivery_min,
       ROUND(100.0*AVG(o.is_late),1) AS late_pct
FROM orders_clean o
JOIN weather_daily w ON w.city = o.city AND w.date = o.order_date
JOIN couriers cr ON cr.courier_id = o.courier_id
WHERE o.status='delivered'
GROUP BY 1,2 ORDER BY 1,2;
-- Answer: the worst case is bike couriers in snow: 48.7 min and 71.8% late (in clear weather 39.3 min and 34.9%);
-- scooters in snow: 38.3 min / 30.5%, cars: 38.8 min / 35.0%. Precipitation barely affects scooters and cars (+1-4 min) but strongly affects bikes (+5-10 min).
-- Data quality: 4 couriers (C0026, C0129, C0223, C0261) have no vehicle_type, covering 548 delivered orders (1%); shown as 'unknown'.


-- =====================================================================
-- 2.10b. By order hour
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT CAST(STRFTIME('%H', order_datetime) AS INT) AS hour, COUNT(*) AS delivered,
       ROUND(AVG(delivery_time_min),1) AS avg_delivery_min, ROUND(100.0*AVG(is_late),1) AS late_pct
FROM orders_clean WHERE status='delivered' GROUP BY 1 ORDER BY 1;
-- Answer: in peak hours 12-13 and 18-20 delivery takes ~40 min and 38-39% of orders are late; at other times ~35 min and 17-21%.


-- =====================================================================
-- 2.10c. By distance group
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT CASE WHEN distance_km < 2 THEN '0-2 km' WHEN distance_km < 4 THEN '2-4 km'
            WHEN distance_km < 6 THEN '4-6 km' ELSE '6+ km' END AS distance_group,
       COUNT(*) AS delivered, ROUND(AVG(delivery_time_min),1) AS avg_delivery_min, ROUND(100.0*AVG(is_late),1) AS late_pct
FROM orders_clean WHERE status='delivered' GROUP BY 1 ORDER BY MIN(distance_km);
-- Answer: 0-2 km: 31.0 min; 2-4 km: 35.7; 4-6 km: 42.3; 6+ km: 53.8 min (36.1% late).
-- The late share is almost flat up to 6 km (27-30%) because promised_time_min also depends on distance.


-- =====================================================================
-- 2.10d. By courier experience (days from hire_date to the order date)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT CASE WHEN days < 60 THEN '<60 days' WHEN days <= 180 THEN '60-180 days' ELSE '>180 days' END AS experience_group,
       COUNT(*) AS delivered, ROUND(AVG(delivery_time_min),1) AS avg_delivery_min, ROUND(100.0*AVG(is_late),1) AS late_pct
FROM (SELECT o.*, CAST(JULIANDAY(o.order_date) - JULIANDAY(cr.hire_date) AS INT) AS days
      FROM orders_clean o JOIN couriers cr ON cr.courier_id = o.courier_id WHERE o.status='delivered')
GROUP BY 1 ORDER BY MIN(days);
-- Answer: under 60 days: 41.6 min and 45.7% late; 60-180: 38.5 min / 32.2%; over 180: 36.6 min / 25.3%.
-- New couriers deliver 5 min slower and are late almost twice as often as experienced ones.


-- =====================================================================
-- 2.11a. Average rating: on time vs late
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT CASE WHEN is_late=1 THEN 'late' ELSE 'on_time' END AS delivery, COUNT(customer_rating) AS rated_orders,
       ROUND(AVG(customer_rating),2) AS avg_rating
FROM orders_clean WHERE status='delivered' GROUP BY 1;
-- Answer: on time 4.51; late 3.35 (a difference of 1.16 points). Only some customers leave a rating (23,538 of 52,655 delivered orders).


-- =====================================================================
-- 2.11b. Average rating by size of the delay
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT CASE WHEN delivery_time_min <= promised_time_min THEN '1) on time'
            WHEN delivery_time_min - promised_time_min <= 10 THEN '2) up to 10 min'
            WHEN delivery_time_min - promised_time_min <= 20 THEN '3) 10-20 min' ELSE '4) over 20 min' END AS lateness,
       COUNT(*) AS delivered, COUNT(customer_rating) AS rated, ROUND(AVG(customer_rating),2) AS avg_rating
FROM orders_clean WHERE status='delivered' GROUP BY 1 ORDER BY 1;
-- Answer: on time 4.51; up to 10 min 3.45; 10-20 min 3.07; over 20 min 2.56. The later the delivery, the lower the rating.


-- =====================================================================
-- 2.11c. Cancel rate by weather (LEFT JOIN so the 163 orders without weather are not lost)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT COALESCE(w.condition,'no_weather_data') AS condition, COUNT(*) AS all_orders, SUM(o.status='cancelled') AS cancelled,
       ROUND(100.0*SUM(o.status='cancelled')/COUNT(*),2) AS cancel_rate_pct
FROM orders_clean o LEFT JOIN weather_daily w ON w.city=o.city AND w.date=o.order_date
GROUP BY 1 ORDER BY cancel_rate_pct DESC;
-- Answer: 6.50% of orders are cancelled in snow, 3.96% in clear weather, 4.04% in rain, 3.55% when cloudy.


-- =====================================================================
-- 2.11d. Cancellation reasons
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT cancel_reason, COUNT(*) AS n, ROUND(100.0*COUNT(*)/SUM(COUNT(*)) OVER (),1) AS share_pct
FROM orders_clean WHERE status='cancelled' GROUP BY 1 ORDER BY n DESC;
-- Answer: customer_changed_mind 40.9%, long_wait 29.1%, courier_not_found 15.3%, restaurant_closed 14.7% (2,244 cancelled orders in total).


-- =====================================================================
-- 2.12. Acquisition channels: customer value vs CAC (customers who signed up in 2024-2025; CAC = 2024-2025 spend / these customers)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
customers_clean AS (
  SELECT customer_id, signup_date, age, COALESCE(gender,'unknown') AS gender, acquisition_channel, device_os, loyalty_member,
         CASE WHEN LOWER(TRIM(city)) IN ('kyiv','kiev') THEN 'Kyiv' WHEN LOWER(TRIM(city)) IN ('odesa','odessa') THEN 'Odesa'
              WHEN LOWER(TRIM(city)) IN ('lviv','lvov') THEN 'Lviv' WHEN LOWER(TRIM(city)) IN ('kharkiv','kharkov') THEN 'Kharkiv'
              WHEN LOWER(TRIM(city)) IN ('dnipro','dnepr') THEN 'Dnipro' END AS city,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY signup_date) AS rn
  FROM customers
)
,
cust AS (
  SELECT customer_id, acquisition_channel FROM customers_clean
  WHERE rn=1 AND signup_date >= '2024-01-01' AND signup_date < '2026-01-01'
),
per_customer AS (
  SELECT c.acquisition_channel AS channel, COUNT(DISTINCT c.customer_id) AS customers,
         SUM(o.status='delivered') AS delivered_orders,
         SUM(CASE WHEN o.status='delivered' THEN o.total_uah END) AS gmv,
         SUM(o.platform_revenue) AS revenue
  FROM cust c LEFT JOIN orders_clean o ON o.customer_id = c.customer_id
  GROUP BY 1
),
spend AS (
  SELECT channel, SUM(spend_uah) AS spend FROM marketing_spend GROUP BY 1
)
SELECT p.channel, p.customers,
       ROUND(p.delivered_orders*1.0/p.customers,2) AS orders_per_customer,
       ROUND(p.gmv/p.customers) AS gmv_per_customer,
       ROUND(p.revenue/p.customers) AS revenue_per_customer,
       COALESCE(s.spend,0) AS spend_uah,
       ROUND(COALESCE(s.spend,0)/p.customers) AS cac,
       ROUND(p.revenue/p.customers - COALESCE(s.spend,0)/p.customers) AS profit_per_customer,
       ROUND((p.revenue/p.customers)/NULLIF(COALESCE(s.spend,0)/p.customers,0),2) AS revenue_to_cac
FROM per_customer p LEFT JOIN spend s ON s.channel = p.channel
ORDER BY revenue_to_cac;
-- Answer: the least efficient channel is tiktok: revenue per customer 365 UAH < CAC 414 UAH (loss of 49 UAH per customer, payback 0.88).
-- The most efficient is referral: 1,551 UAH of revenue at a CAC of 100 UAH (payback 15.5x). google_ads 2.42x, instagram 1.78x. organic has no spend: 1,093 UAH per customer.
-- Limitation: revenue = platform revenue over the whole observation period, 2024 customers had more time than 2025 customers; courier costs are not included.


-- =====================================================================
-- 2.13a. Promo codes (delivered orders; COALESCE for orders without a code)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT COALESCE(promo_code,'no_promo') AS promo, COUNT(*) AS orders, ROUND(AVG(subtotal_uah),1) AS avg_subtotal,
       ROUND(SUM(discount_clean)) AS discounts, ROUND(SUM(platform_revenue)) AS platform_revenue,
       ROUND(SUM(platform_revenue)*1.0/COUNT(*),1) AS revenue_per_order
FROM orders_clean WHERE status='delivered' GROUP BY 1 ORDER BY orders DESC;
-- Answer: no promo: 42,175 orders, average subtotal 586 UAH, revenue 140 UAH per order;
-- WELCOME20 3,472 orders, discounts 355,840 UAH, revenue only 41 UAH per order; FRIDAY15 average subtotal 624 UAH (Fridays only); FREEDEL 593 UAH; SUMMER10 615 UAH.


-- =====================================================================
-- 2.13b. Share of WELCOME20 customers who placed at least one more delivered order
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
w AS (
  SELECT customer_id, MIN(order_datetime) AS welcome_dt
  FROM orders_clean WHERE promo_code='WELCOME20' AND status='delivered' GROUP BY 1
)
SELECT COUNT(*) AS welcome_customers,
       SUM(EXISTS (SELECT 1 FROM orders_clean o WHERE o.customer_id=w.customer_id AND o.status='delivered' AND o.order_datetime > w.welcome_dt)) AS came_back,
       ROUND(100.0*SUM(EXISTS (SELECT 1 FROM orders_clean o WHERE o.customer_id=w.customer_id AND o.status='delivered' AND o.order_datetime > w.welcome_dt))/COUNT(*),1) AS repeat_pct
FROM w;
-- Answer: of 3,472 WELCOME20 customers, 2,471 came back, i.e. 71.2%.
-- For context: among customers whose first order was without WELCOME20, 74.3% came back (2,049 of 2,756, query below). The promo code does not increase repeat orders.


-- =====================================================================
-- 2.13c. Control comparison: customer return by first order (with and without WELCOME20)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
first_o AS (
  SELECT customer_id, promo_code, order_datetime,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_datetime) AS rn
  FROM orders_clean WHERE status = 'delivered'
)
SELECT CASE WHEN f.promo_code = 'WELCOME20' THEN 'first=WELCOME20' ELSE 'first=other' END AS grp,
       COUNT(*) AS customers,
       SUM(EXISTS (SELECT 1 FROM orders_clean o WHERE o.customer_id = f.customer_id AND o.status = 'delivered'
                   AND o.order_datetime > f.order_datetime)) AS repeaters,
       ROUND(100.0 * SUM(EXISTS (SELECT 1 FROM orders_clean o WHERE o.customer_id = f.customer_id AND o.status = 'delivered'
                   AND o.order_datetime > f.order_datetime)) / COUNT(*), 1) AS repeat_pct
FROM first_o f WHERE rn = 1 GROUP BY 1;
-- Answer: 71.2% vs 74.3%. This is correlation: customers chose whether to use the code. Causality is tested in Python (task 4.16).
-- Limitation: 'without WELCOME20' includes customers who signed up before 2024 (their first order in the data may not be their real first order).


-- =====================================================================
-- 2.14a. A/B test: conversion, average order value, median checkout time (SQLite has no MEDIAN, so ROW_NUMBER is used)
-- =====================================================================
WITH ranked AS (
  SELECT test_group, checkout_time_sec,
         ROW_NUMBER() OVER (PARTITION BY test_group ORDER BY checkout_time_sec) AS rn,
         COUNT(*) OVER (PARTITION BY test_group) AS cnt
  FROM ab_test_sessions WHERE checkout_time_sec IS NOT NULL
),
med AS (
  SELECT test_group, AVG(checkout_time_sec) AS median_sec FROM ranked
  WHERE rn IN ((cnt+1)/2, (cnt+2)/2) GROUP BY 1
),
agg AS (
  SELECT test_group, COUNT(*) AS sessions, SUM(converted) AS orders,
         ROUND(100.0*SUM(converted)/COUNT(*),2) AS conversion_pct,
         ROUND(AVG(CASE WHEN converted=1 THEN order_value_uah END),1) AS avg_order_value
  FROM ab_test_sessions GROUP BY 1
)
SELECT a.*, m.median_sec FROM agg a JOIN med m USING (test_group);
-- Answer: control 15,802 sessions, conversion 11.20%, order value 576.8 UAH, median 83 s; treatment 16,198 sessions, conversion 12.42%, order value 569.3 UAH, median 70 s.
-- The groups are about the same size (49.4% / 50.6%; difference of 396 sessions). Significance is tested in Python (block 4.5-4.8).


-- =====================================================================
-- 2.14b. A/B test by device_os
-- =====================================================================
SELECT device_os, test_group, COUNT(*) AS sessions, SUM(converted) AS orders,
       ROUND(100.0*SUM(converted)/COUNT(*),2) AS conversion_pct,
       ROUND(AVG(CASE WHEN converted=1 THEN order_value_uah END),1) AS avg_order_value
FROM ab_test_sessions GROUP BY 1,2 ORDER BY 1,2;
-- Answer: treatment conversion lift: iOS +2.01 pp (11.45% -> 13.46%), Web +1.27 pp (9.12% -> 10.39%), Android +0.47 pp (11.60% -> 12.07%).
-- Note: 6,176 unique customers across 32,000 sessions, and 5,293 of them appeared in both groups (randomization by session, not by customer).



-- =====================================================================
-- 2.15. ROW_NUMBER: order number in the customer's history (delivered orders)
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
numbered AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_datetime) AS order_number
  FROM orders_clean WHERE status = 'delivered'
)
SELECT CASE WHEN order_number = 1 THEN '1st order' ELSE 'next orders' END AS order_type,
       COUNT(*) AS orders,
       ROUND(AVG(total_uah),1) AS avg_total,
       ROUND(AVG(subtotal_uah),1) AS avg_subtotal,
       ROUND(100.0*AVG(promo_code IS NOT NULL),1) AS promo_share_pct,
       ROUND(100.0*AVG(CASE WHEN promo_code = 'WELCOME20' THEN 1 ELSE 0 END),1) AS welcome20_pct
FROM numbered GROUP BY 1 ORDER BY 1;
-- Answer: first order: amount paid 557.9 UAH, later orders 605.7 UAH; but the food value (subtotal) is almost the same: 592.1 vs 589.5 UAH.
-- The difference in amount paid is explained by promo codes: 61.7% of first orders have a promo code (55.7% are WELCOME20) vs 14.3% of later orders.
-- Limitation: "first" is counted within the data (2024-2025); 6,218 of 7,000 customers have at least one delivered order.


-- =====================================================================
-- 2.16. RANK: top-3 restaurants by GMV in each city in 2025
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
rest_gmv AS (
  SELECT o.city, o.restaurant_id, r.restaurant_name, r.cuisine, ROUND(SUM(o.total_uah)) AS gmv_2025
  FROM orders_clean o JOIN restaurants r ON r.restaurant_id = o.restaurant_id
  WHERE o.status = 'delivered' AND STRFTIME('%Y', o.order_date) = '2025'
  GROUP BY 1,2,3,4
),
ranked AS (
  SELECT *, RANK() OVER (PARTITION BY city ORDER BY gmv_2025 DESC) AS rnk FROM rest_gmv
)
SELECT city, rnk, restaurant_name, cuisine, gmv_2025 FROM ranked WHERE rnk <= 3 ORDER BY city, rnk;
-- Answer: city leaders: Kyiv Big Patty (424.6k UAH), Dnipro Little Maki (426.3k), Lviv Fresh Patty (277.9k), Odesa Lucky Pizzeria (262.2k), Kharkiv Happy Maki (256.5k).
-- RANK (not ROW_NUMBER) so that equal GMV values get the same rank. There are no ties in this data.


-- =====================================================================
-- 2.17. LAG: GMV change vs the previous month and vs the same month last year
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
monthly AS (
  SELECT STRFTIME('%Y-%m', order_date) AS month, SUM(total_uah) AS gmv
  FROM orders_clean WHERE status = 'delivered' GROUP BY 1
)
SELECT month, ROUND(gmv) AS gmv,
       ROUND(100.0*(gmv - LAG(gmv,1)  OVER (ORDER BY month)) / LAG(gmv,1)  OVER (ORDER BY month), 1) AS mom_pct,
       ROUND(100.0*(gmv - LAG(gmv,12) OVER (ORDER BY month)) / LAG(gmv,12) OVER (ORDER BY month), 1) AS yoy_pct
FROM monthly ORDER BY month;
-- Answer: December 2025 GMV is 2.34 million UAH: +15.0% vs November and +42.5% vs December 2024. Year-over-year growth is slowing: from +124.1% (January 2025) to +42.5% (December).
-- Largest month-over-month drop: April 2025 (-11.2%); largest jump: October 2025 (+18.7%).
-- LAG(gmv,12) is valid because the data has 24 consecutive months with no gaps.


-- =====================================================================
-- 2.18a. Running total: GMV year to date
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
monthly AS (
  SELECT STRFTIME('%Y', order_date) AS year, STRFTIME('%Y-%m', order_date) AS month, SUM(total_uah) AS gmv
  FROM orders_clean WHERE status = 'delivered' GROUP BY 1,2
)
SELECT year, month, ROUND(gmv) AS gmv,
       ROUND(SUM(gmv) OVER (PARTITION BY year ORDER BY month)) AS ytd_gmv
FROM monthly ORDER BY month;
-- Answer: cumulative GMV at year end: 2024 = 12,113,085 UAH, 2025 = 19,480,462 UAH (matches 2.5).


-- =====================================================================
-- 2.18b. Pareto rule: how many restaurants give 80% of GMV
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
rest_gmv AS (
  SELECT restaurant_id, SUM(total_uah) AS gmv
  FROM orders_clean WHERE status = 'delivered' GROUP BY 1
),
pareto AS (
  SELECT restaurant_id, gmv,
         ROW_NUMBER() OVER (ORDER BY gmv DESC) AS rn,
         SUM(gmv) OVER (ORDER BY gmv DESC) * 1.0 / SUM(gmv) OVER () AS cum_share
  FROM rest_gmv
)
SELECT COUNT(*) AS restaurants_in_data,
       (SELECT MIN(rn) FROM pareto WHERE cum_share >= 0.8) AS restaurants_for_80pct,
       ROUND(100.0*(SELECT MIN(rn) FROM pareto WHERE cum_share >= 0.8)/COUNT(*),1) AS pct_of_restaurants,
       (SELECT ROUND(100.0*cum_share,1) FROM pareto WHERE rn = 10) AS top10_share_pct
FROM pareto;
-- Answer: 80% of GMV comes from 103 of 186 restaurants (55.4%), and the top 10 give only 17.3%. The 80/20 rule does not hold here: turnover is spread evenly, with no dependence on a few restaurants.


-- =====================================================================
-- 2.19a. LEAD: average days between orders by acquisition channel
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
customers_clean AS (
  SELECT customer_id, signup_date, age, COALESCE(gender,'unknown') AS gender, acquisition_channel, device_os, loyalty_member,
         CASE WHEN LOWER(TRIM(city)) IN ('kyiv','kiev') THEN 'Kyiv' WHEN LOWER(TRIM(city)) IN ('odesa','odessa') THEN 'Odesa'
              WHEN LOWER(TRIM(city)) IN ('lviv','lvov') THEN 'Lviv' WHEN LOWER(TRIM(city)) IN ('kharkiv','kharkov') THEN 'Kharkiv'
              WHEN LOWER(TRIM(city)) IN ('dnipro','dnepr') THEN 'Dnipro' END AS city,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY signup_date) AS rn
  FROM customers
),
gaps AS (
  SELECT customer_id, order_datetime,
         LEAD(order_datetime) OVER (PARTITION BY customer_id ORDER BY order_datetime) AS next_dt
  FROM orders_clean WHERE status = 'delivered'
)
SELECT c.acquisition_channel AS channel, COUNT(g.next_dt) AS gaps,
       ROUND(AVG(JULIANDAY(g.next_dt) - JULIANDAY(g.order_datetime)),1) AS avg_days_between
FROM gaps g JOIN customers_clean c ON c.customer_id = g.customer_id AND c.rn = 1
WHERE g.next_dt IS NOT NULL
GROUP BY 1 ORDER BY avg_days_between;
-- Answer: referral 16.9 days, organic 20.1, google_ads 20.6, instagram 23.8, tiktok 27.8. Referral customers order almost twice as often as tiktok customers.
-- A customer's last order has next_dt = NULL and is excluded from the average (WHERE next_dt IS NOT NULL).


-- =====================================================================
-- 2.19b. LEAD: average days between orders for loyalty_member = 1 / 0
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
customers_clean AS (
  SELECT customer_id, signup_date, age, COALESCE(gender,'unknown') AS gender, acquisition_channel, device_os, loyalty_member,
         CASE WHEN LOWER(TRIM(city)) IN ('kyiv','kiev') THEN 'Kyiv' WHEN LOWER(TRIM(city)) IN ('odesa','odessa') THEN 'Odesa'
              WHEN LOWER(TRIM(city)) IN ('lviv','lvov') THEN 'Lviv' WHEN LOWER(TRIM(city)) IN ('kharkiv','kharkov') THEN 'Kharkiv'
              WHEN LOWER(TRIM(city)) IN ('dnipro','dnepr') THEN 'Dnipro' END AS city,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY signup_date) AS rn
  FROM customers
),
gaps AS (
  SELECT customer_id, order_datetime,
         LEAD(order_datetime) OVER (PARTITION BY customer_id ORDER BY order_datetime) AS next_dt
  FROM orders_clean WHERE status = 'delivered'
)
SELECT c.loyalty_member, COUNT(g.next_dt) AS gaps,
       ROUND(AVG(JULIANDAY(g.next_dt) - JULIANDAY(g.order_datetime)),1) AS avg_days_between
FROM gaps g JOIN customers_clean c ON c.customer_id = g.customer_id AND c.rn = 1
WHERE g.next_dt IS NOT NULL
GROUP BY 1 ORDER BY 1;
-- Answer: loyalty members order every 17.6 days, the others every 21.5 days.
-- This is correlation: it is unknown whether the program changes behavior or whether frequent customers simply join it (tested in Python, tasks 4.15-4.16).


-- #####################################################################
-- 2.20. FINAL QUERIES: one per key question (KQ1-KQ7)
-- #####################################################################


-- =====================================================================
-- KQ1. How did orders, revenue and average order value change in 2024-2025? Is there seasonality?
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
monthly AS (
  SELECT STRFTIME('%Y', order_date) AS year, STRFTIME('%Y-%m', order_date) AS month,
         COUNT(*) AS delivered, SUM(total_uah) AS gmv
  FROM orders_clean WHERE status = 'delivered' GROUP BY 1,2
)
SELECT year, month, delivered, ROUND(gmv) AS gmv, ROUND(gmv*1.0/delivered,1) AS aov,
       ROUND(100.0*(gmv - LAG(gmv,12) OVER (ORDER BY month)) / LAG(gmv,12) OVER (ORDER BY month),1) AS gmv_yoy_pct,
       ROUND(gmv / AVG(gmv) OVER (PARTITION BY year), 2) AS seasonality_index  -- 1.00 = the average month of this year
FROM monthly ORDER BY month;
-- Answer: GMV grew by 60.8% (12.11 -> 19.48 million UAH), delivered orders by 61.0%, average order value did not change (~600 UAH).
-- Seasonality exists: in 2025 December = 1.44 of the average month, July = 0.79. Peak October-January, dip June-July.
-- In 2024 the index is distorted by the growth trend (January 0.72, December 1.63), so seasonality is judged on 2025.


-- =====================================================================
-- KQ2. Which cities, cuisines and restaurants bring in the most money?
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
totals AS (SELECT SUM(platform_revenue) AS rev FROM orders_clean)
SELECT 'city' AS dimension, city AS name, SUM(status='delivered') AS delivered,
       ROUND(SUM(CASE WHEN status='delivered' THEN total_uah END)) AS gmv,
       ROUND(SUM(platform_revenue)) AS platform_revenue,
       ROUND(100.0*SUM(platform_revenue)/(SELECT rev FROM totals),1) AS revenue_share_pct
FROM orders_clean GROUP BY city
UNION ALL
SELECT 'cuisine', cuisine, SUM(status='delivered'),
       ROUND(SUM(CASE WHEN status='delivered' THEN total_uah END)),
       ROUND(SUM(platform_revenue)),
       ROUND(100.0*SUM(platform_revenue)/(SELECT rev FROM totals),1)
FROM orders_clean GROUP BY cuisine
ORDER BY 1, 5 DESC;
-- Answer: Kyiv gives 40.9% of platform revenue while having 37.6% of restaurants (70 of 186). Cuisines: Pizza and Sushi 22.5% of revenue each (1.50 million UAH each).
-- Restaurants: top-3 per city in 2.16; 80% of GMV comes from 103 of 186 restaurants (2.18b), so there is no strong concentration.


-- =====================================================================
-- KQ3. What affects delivery time and late share: distance, weather, hour, vehicle?
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
d AS (
  SELECT o.*, w.condition, COALESCE(cr.vehicle_type,'unknown') AS vehicle_type,
         CASE WHEN o.distance_km < 2 THEN '0-2 km' WHEN o.distance_km < 4 THEN '2-4 km'
              WHEN o.distance_km < 6 THEN '4-6 km' ELSE '6+ km' END AS distance_group,
         CASE WHEN CAST(STRFTIME('%H', o.order_datetime) AS INT) IN (12,13,18,19,20) THEN 'peak (12-13, 18-20)' ELSE 'off-peak' END AS hour_group,
         CASE WHEN JULIANDAY(o.order_date) - JULIANDAY(cr.hire_date) < 60 THEN '<60 days'
              WHEN JULIANDAY(o.order_date) - JULIANDAY(cr.hire_date) <= 180 THEN '60-180 days' ELSE '>180 days' END AS experience
  FROM orders_clean o
  LEFT JOIN weather_daily w ON w.city = o.city AND w.date = o.order_date
  JOIN couriers cr ON cr.courier_id = o.courier_id
  WHERE o.status = 'delivered'
)
SELECT 'weather' AS factor, COALESCE(condition,'no_data') AS level, COUNT(*) AS delivered, ROUND(AVG(delivery_time_min),1) AS avg_min, ROUND(100.0*AVG(is_late),1) AS late_pct FROM d GROUP BY 2
UNION ALL SELECT 'vehicle', vehicle_type, COUNT(*), ROUND(AVG(delivery_time_min),1), ROUND(100.0*AVG(is_late),1) FROM d GROUP BY 2
UNION ALL SELECT 'hour', hour_group, COUNT(*), ROUND(AVG(delivery_time_min),1), ROUND(100.0*AVG(is_late),1) FROM d GROUP BY 2
UNION ALL SELECT 'distance', distance_group, COUNT(*), ROUND(AVG(delivery_time_min),1), ROUND(100.0*AVG(is_late),1) FROM d GROUP BY 2
UNION ALL SELECT 'courier_experience', experience, COUNT(*), ROUND(AVG(delivery_time_min),1), ROUND(100.0*AVG(is_late),1) FROM d GROUP BY 2;
-- Answer: all four factors matter. Snow: 42.6 min and 48.2% late (clear: 36.6 min and 25.0%); bike: 40.9 min and 41.4% (scooter: 34.8 min and 18.8%);
-- peak hours 12-13 and 18-20: 40.3 min and 38.7% (off-peak: 34.9 min and 19.6%); distance 6+ km: 53.8 min (0-2 km: 31.0 min); couriers under 60 days: 45.7% late (over 180 days: 25.3%).
-- Strongest combination: a bike courier in snow, 71.8% late (2.10a). This query shows each factor separately; their joint effect is tested in Python.


-- =====================================================================
-- KQ4. How are lateness and weather related to customer ratings and cancellations?
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
x AS (
  SELECT o.*, w.condition,
         CASE WHEN delivery_time_min <= promised_time_min THEN '1) on time'
              WHEN delivery_time_min - promised_time_min <= 10 THEN '2) up to 10 min'
              WHEN delivery_time_min - promised_time_min <= 20 THEN '3) 10-20 min' ELSE '4) over 20 min' END AS lateness
  FROM orders_clean o LEFT JOIN weather_daily w ON w.city = o.city AND w.date = o.order_date
)
SELECT 'avg_rating by lateness' AS metric, lateness AS grp, COUNT(customer_rating) AS n, ROUND(AVG(customer_rating),2) AS value
FROM x WHERE status = 'delivered' GROUP BY lateness
UNION ALL
SELECT 'cancel_rate_pct by weather', COALESCE(condition,'no_data'), COUNT(*), ROUND(100.0*SUM(status='cancelled')/COUNT(*),2)
FROM x GROUP BY 2;
-- Answer: the rating falls from 4.51 (on time) to 3.45 (up to 10 min), 3.07 (10-20 min) and 2.56 (over 20 min). Cancellations in snow 6.50% vs 3.96% in clear weather; rain (4.04%) is almost the same as clear weather.
-- The data shows an association but does not prove causality; significance is tested in Python (4.10, 4.12).


-- =====================================================================
-- KQ5. Which acquisition channels bring the most valuable customers and how much does one customer cost?
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
customers_clean AS (
  SELECT customer_id, signup_date, age, COALESCE(gender,'unknown') AS gender, acquisition_channel, device_os, loyalty_member,
         CASE WHEN LOWER(TRIM(city)) IN ('kyiv','kiev') THEN 'Kyiv' WHEN LOWER(TRIM(city)) IN ('odesa','odessa') THEN 'Odesa'
              WHEN LOWER(TRIM(city)) IN ('lviv','lvov') THEN 'Lviv' WHEN LOWER(TRIM(city)) IN ('kharkiv','kharkov') THEN 'Kharkiv'
              WHEN LOWER(TRIM(city)) IN ('dnipro','dnepr') THEN 'Dnipro' END AS city,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY signup_date) AS rn
  FROM customers
),
cust AS (
  SELECT customer_id, acquisition_channel FROM customers_clean
  WHERE rn = 1 AND signup_date >= '2024-01-01' AND signup_date < '2026-01-01'
),
per_customer AS (
  SELECT c.acquisition_channel AS channel, COUNT(DISTINCT c.customer_id) AS customers,
         SUM(o.status='delivered') AS delivered_orders,
         SUM(CASE WHEN o.status='delivered' THEN o.total_uah END) AS gmv,
         SUM(o.platform_revenue) AS revenue
  FROM cust c LEFT JOIN orders_clean o ON o.customer_id = c.customer_id
  GROUP BY 1
),
spend AS (SELECT channel, SUM(spend_uah) AS spend FROM marketing_spend GROUP BY 1)
SELECT p.channel, p.customers,
       ROUND(p.delivered_orders*1.0/p.customers,2) AS orders_per_customer,
       ROUND(p.gmv/p.customers) AS gmv_per_customer,
       ROUND(p.revenue/p.customers) AS revenue_per_customer,
       COALESCE(s.spend,0) AS spend_uah,
       ROUND(COALESCE(s.spend,0)/p.customers) AS cac,
       ROUND(p.revenue/p.customers - COALESCE(s.spend,0)/p.customers) AS profit_per_customer,
       ROUND((p.revenue/p.customers)/NULLIF(COALESCE(s.spend,0)/p.customers,0),2) AS revenue_to_cac
FROM per_customer p LEFT JOIN spend s ON s.channel = p.channel
ORDER BY revenue_to_cac;
-- Answer: the most valuable is referral: 1,551 UAH of revenue per customer at a CAC of 100 UAH (payback 15.5x). Organic with no spend gives 1,093 UAH per customer.
-- The weakest is tiktok: 365 UAH of revenue vs a CAC of 414 UAH (payback 0.88x, loss of 49 UAH per customer). google_ads 2.42x, instagram 1.78x.
-- Limitation: 2024 customers had more time to order than 2025 customers; revenue does not include courier costs.


-- =====================================================================
-- KQ6. Do promo codes work: do they increase basket size and repeat orders?
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
)
SELECT COALESCE(promo_code,'no_promo') AS promo, COUNT(*) AS orders, ROUND(AVG(subtotal_uah),1) AS avg_subtotal,
       ROUND(SUM(discount_clean)) AS discounts, ROUND(SUM(platform_revenue)) AS platform_revenue,
       ROUND(SUM(platform_revenue)*1.0/COUNT(*),1) AS revenue_per_order
FROM orders_clean WHERE status = 'delivered' GROUP BY 1 ORDER BY orders DESC;
-- Answer: the basket (subtotal) with a promo code is slightly higher (593-624 UAH vs 586 UAH without), but platform revenue per order is much lower: WELCOME20 41 UAH, FRIDAY15 53 UAH, SUMMER10 85 UAH, FREEDEL 118 UAH vs 140 UAH without a promo code.
-- Repeat orders: after WELCOME20, 71.2% of customers came back vs 74.3% among those whose first order had no such code (2.13b-c). No increase in the repeat rate is visible.
-- The basket difference must be tested statistically (4.14): FRIDAY15 applies only on Fridays, so it has to be compared with other Fridays.


-- =====================================================================
-- KQ7. Should the new checkout be launched for all users (A/B test)?
-- =====================================================================
WITH dedup AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_datetime) AS rn
  FROM orders
),
orders_clean AS (
  SELECT d.*, r.city, r.cuisine, r.commission_rate,
         DATE(d.order_datetime) AS order_date,
         LOWER(TRIM(d.payment_method)) AS payment_clean,
         ABS(d.discount_uah) AS discount_clean,
         CASE WHEN d.status = 'delivered'
              THEN d.subtotal_uah * r.commission_rate + d.delivery_fee_uah - ABS(d.discount_uah) END AS platform_revenue,
         CASE WHEN d.status = 'delivered'
              THEN CASE WHEN d.delivery_time_min > d.promised_time_min THEN 1 ELSE 0 END END AS is_late
  FROM dedup d
  JOIN restaurants r ON r.restaurant_id = d.restaurant_id
  WHERE d.rn = 1
    AND d.distance_km > 0 AND d.distance_km <= 50
    AND (d.delivery_time_min IS NULL OR (d.delivery_time_min >= 0 AND d.delivery_time_min <= 300))
),
ranked AS (
  SELECT test_group, checkout_time_sec,
         ROW_NUMBER() OVER (PARTITION BY test_group ORDER BY checkout_time_sec) AS rn,
         COUNT(*) OVER (PARTITION BY test_group) AS cnt
  FROM ab_test_sessions
),
med AS (
  SELECT test_group, AVG(checkout_time_sec) AS median_sec FROM ranked
  WHERE rn IN ((cnt+1)/2, (cnt+2)/2) GROUP BY 1
),
agg AS (
  SELECT test_group, COUNT(*) AS sessions, SUM(converted) AS orders,
         ROUND(100.0*SUM(converted)/COUNT(*),2) AS conversion_pct,
         ROUND(AVG(CASE WHEN converted=1 THEN order_value_uah END),1) AS avg_order_value
  FROM ab_test_sessions GROUP BY 1
)
SELECT a.*, m.median_sec FROM agg a JOIN med m USING (test_group);
-- Answer: treatment conversion is 12.42% vs 11.20% (+1.22 pp, +10.9% relative), median checkout time 70 s vs 83 s, average order value 569 vs 577 UAH.
-- Preliminary: yes, there is a positive effect on conversion, strongest on iOS (+2.01 pp), weakest on Android (+0.47 pp). Statistical significance and the estimate of extra orders are done in Python (4.5-4.9).
-- Limitation: randomization by session, not by customer (5,293 of 6,176 customers appeared in both groups).
