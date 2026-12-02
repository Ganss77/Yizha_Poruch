# Data dictionary

Dataset of the food delivery service YizhaPoruch, 01.01.2024 - 31.12.2025, all amounts in UAH. Raw row counts are in brackets; clean counts are given where cleaning changed them. See the change log (`spreadsheets/change_log.csv`) for every cleaning decision.

## orders (55,078 raw, 54,899 clean)

One row per order. The city of an order is the city of its restaurant.

| Column | Type | Description |
|---|---|---|
| order_id | text, PK | order identifier |
| customer_id | text, FK | customer |
| restaurant_id | text, FK | restaurant |
| courier_id | text, FK | courier; blank for cancelled orders with reason `courier_not_found` |
| order_datetime | datetime | date and time of the order |
| platform | text | ios / android / web |
| payment_method | text | card, cash, apple_pay, google_pay (cleaned from 16 spellings) |
| items_count | integer | number of items |
| subtotal_uah | number | food value |
| discount_uah | number | promo discount (absolute value after cleaning) |
| delivery_fee_uah | number | delivery fee |
| total_uah | number | amount paid: subtotal - discount + delivery fee |
| tip_uah | number | tip to the courier |
| promo_code | text | WELCOME20 (first order, -20%), FRIDAY15 (Friday, -15%), FREEDEL (free delivery), SUMMER10 (summer 2025, -10%); blank = no promo |
| distance_km | number | distance from restaurant to customer (valid range 0-50 km, exclusive of 0) |
| status | text | delivered / cancelled |
| cancel_reason | text | reason, only for cancelled orders |
| prep_time_min | number | actual restaurant preparation time |
| promised_time_min | number | delivery time promised by the app |
| delivery_time_min | number | actual time from order to delivery; later than promised = late |
| customer_rating | number | rating 1-5; blank for many orders (normal) |

Columns added during cleaning (Sheets / SQL):

| Column | Description |
|---|---|
| order_date, month, year_month, weekday, hour | derived from order_datetime; year_month has the format `2024-01` |
| city, cuisine, commission_rate | from restaurants (commission converted from text `15.0%` to number `0.15`) |
| acquisition_channel | from customers |
| subtotal_check | 0 when total = subtotal - discount + delivery fee |
| is_outlier | 1 for IQR outliers in delivery time or order amount (kept, not removed) |
| is_late | 1 if delivery_time_min > promised_time_min (delivered orders only) |
| platform_revenue | subtotal x commission_rate + delivery fee - discount (delivered orders only) |

## customers (7,025 raw, 7,000 clean)

| Column | Type | Description |
|---|---|---|
| customer_id | text, PK | customer |
| signup_date | date | registration date (from June 2023) |
| city | text, FK | city, cleaned from 18 spellings to 5 values |
| age | number | age; impossible values blanked, 386 blanks kept |
| gender | text | F / M / unknown (560 blanks replaced with `unknown`) |
| acquisition_channel | text | organic, google_ads, instagram, tiktok, referral |
| device_os | text | main device |
| loyalty_member | integer | 1 if in the loyalty program (free delivery) |

## restaurants (186)

| Column | Type | Description |
|---|---|---|
| restaurant_id | text, PK | restaurant |
| restaurant_name | text | name |
| city | text, FK | city |
| cuisine | text | cuisine |
| price_level | integer | price level 1-3 |
| avg_prep_time_min | number | declared average preparation time |
| commission_rate | number | share of subtotal paid to the service |
| partner_since | date | start of cooperation |

## couriers (375)

| Column | Type | Description |
|---|---|---|
| courier_id | text, PK | courier |
| city | text, FK | city |
| vehicle_type | text | bike / scooter / car (4 couriers without value, shown as `unknown`) |
| employment_type | text | full-time / part-time |
| hire_date | date | hire date |
| courier_age | integer | age |

## cities (5)

| Column | Type | Description |
|---|---|---|
| city | text, PK | Kyiv, Lviv, Odesa, Kharkiv, Dnipro |
| region | text | region |
| latitude, longitude | number | coordinates for the map |
| population_k | integer | population in thousands |
| launch_date | date | launch date of the service in the city |

## weather_daily (3,798)

Primary key (city, date). Joined to orders by restaurant city and order date (no direct foreign key). 163 orders have no weather record.

| Column | Type | Description |
|---|---|---|
| city | text | city |
| date | date | day (to 31.01.2026) |
| condition | text | clear / cloudy / rain / snow |
| temp_c | number | average temperature |
| precipitation_mm | number | precipitation |

## marketing_spend (480)

Primary key (month, city, channel). The channel matches `customers.acquisition_channel` (logical link). Organic has no spend; for referral the spend is invitation bonuses.

| Column | Type | Description |
|---|---|---|
| month | date | first day of the month |
| city | text | city |
| channel | text | channel |
| spend_uah | number | spend |

## ab_test_sessions (32,000)

Sessions where a customer reached checkout, 15.10 - 30.11.2025.

| Column | Type | Description |
|---|---|---|
| session_id | text, PK | session |
| customer_id | text, FK | customer |
| session_datetime | datetime | session time |
| test_group | text | control (old checkout) / treatment (new one-click checkout) |
| device_os | text | device |
| city | text | city |
| checkout_time_sec | number | seconds on the checkout screen |
| converted | integer | 1 if the session ended with an order |
| order_value_uah | number | order amount, only when converted = 1 |

## new_orders (300)

New orders of January 2026 without actual delivery time (for the optional prediction task; not used in SQL and Tableau).

## Tableau calculated fields

| Field | Definition |
|---|---|
| GMV | `total_uah` of delivered orders |
| Platform Revenue | `subtotal_uah * commission_rate + delivery_fee_uah - discount_uah` of delivered orders |
| Delivered Orders | distinct count of delivered `order_id` |
| AOV | GMV / Delivered Orders |
| Cancel Rate | cancelled orders / all orders |
| Is Late (param) | 1 if `delivery_time_min > promised_time_min + [Allowed lateness (min)]` (delivered only) |
| Late Share | average of Is Late (param) |
| Distance Group | 0-2, 2-4, 4-6, 6+ km |
| Lateness Group | on time, up to 10 min, 10-20 min, 20+ min late (delivered only) |
| First Order Date | `{ FIXED [customer_id] : MIN(order_datetime of delivered orders) }` |
| New vs Returning | New if the order is the customer's first delivered order, else Returning |
| Orders per Customer / Group | `{ FIXED [customer_id] : COUNTD(delivered order_id) }` grouped into 1, 2, 3-5, 6-10, 10+ |
| City Share of GMV | `SUM([GMV]) / { FIXED : SUM([GMV]) }` |

Parameters: **Top N** (5-20, restaurant ranking) and **Allowed lateness (min)** (0-15, scenario for Is Late).
