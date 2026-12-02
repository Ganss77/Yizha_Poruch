# Tableau blocks 3.2-3.5: field types, calculated fields, LOD, parameters

Data source: `clean_orders.csv`, `clean_customers.csv` + `restaurants`, `couriers`, `cities`, `weather_daily`, `marketing_spend` (relationships as in 3.1).
All formulas follow the project brief (GMV, Platform Revenue, Is Late are **row-level** fields; they are aggregated with SUM / AVG in the views).
Control values were computed from the same CSV files outside Tableau. If Tableau shows a different number, the field or relationship is wrong.

---

## 0. Preparation (do this before creating any field)

1. **Rename or hide the two raw columns that Tableau would display with the same caption as our new fields:**
   - `platform_revenue` -> rename to `platform_revenue (sheets)`
   - `is_late` -> rename to `is_late (sheets)`
   - Hide the text columns `month`, `weekday`, `hour` (we use `order_datetime` instead). Keep `year_month`.
2. **Several tables have columns with the same name** (`city`, `cuisine`, `commission_rate`, `acquisition_channel`, `customer_id`, `restaurant_id`, `courier_id`). In every formula use the one that belongs to **`clean_orders`** (its values were checked against the lookup tables: 0 mismatches). Hide the duplicates from the other tables in the data pane to avoid picking the wrong one. If Tableau refuses to hide a field that a relationship uses, leave it.

---

## 3.2 Field types

| Field | Table | Type |
|---|---|---|
| `order_datetime` | clean_orders | **Date & Time** |
| `order_date` | clean_orders | **Date** |
| `year_month` (text like `2024-01`) | clean_orders | leave as String |
| `signup_date` | clean_customers | **Date** |
| `date` | weather_daily | **Date** |
| `month` | marketing_spend | **Date** |
| `partner_since`, `hire_date`, `launch_date` | restaurants, couriers, cities | **Date** |
| `order_id`, `customer_id`, `restaurant_id`, `courier_id` | all | **Dimension** (discrete, String). Never a measure |
| `latitude`, `longitude` | cities | Right-click -> Geographic Role -> **Latitude** / **Longitude** |
| `city` (cities table) | cities | Geographic Role -> **City** (optional, helps the map) |

After you set the types, `SUM(order_id)` must not be possible. If an ID shows under Measures, drag it to Dimensions and change its type to String.

---

## 3.3 Calculated fields

Create each one with Analysis -> Create Calculated Field. Names are exact (they are used in later formulas).

```
// Row-level
GMV
IF [status] = "delivered" THEN [total_uah] END

Platform Revenue
IF [status] = "delivered" THEN
    [subtotal_uah] * [commission_rate] + [delivery_fee_uah] - [discount_uah]
END

Is Late
IF [status] = "delivered" THEN
    IF [delivery_time_min] > [promised_time_min] + [Allowed lateness (min)] THEN 1 ELSE 0 END
END

Distance Group
IF [distance_km] < 2 THEN "0-2 km"
ELSEIF [distance_km] < 4 THEN "2-4 km"
ELSEIF [distance_km] < 6 THEN "4-6 km"
ELSE "6+ km" END

Order Hour
DATEPART('hour', [order_datetime])
```

```
// Aggregates
Delivered Orders
COUNTD(IF [status] = "delivered" THEN [order_id] END)

AOV
SUM([GMV]) / [Delivered Orders]

Cancel Rate
COUNTD(IF [status] = "cancelled" THEN [order_id] END) / COUNTD([order_id])

Late Share
AVG([Is Late])
```

`Is Late` is created after the parameter `Allowed lateness (min)` (section 3.5), because the formula uses it. Create the parameters first.

**Extra fields needed by the dashboards in 3.6-3.7:**

```
Lateness Group        // fixed groups for ratings (3.7); does NOT use the parameter
IF [status] <> "delivered" THEN NULL
ELSEIF [delivery_time_min] <= [promised_time_min] THEN "1. On time"
ELSEIF [delivery_time_min] - [promised_time_min] <= 10 THEN "2. Up to 10 min late"
ELSEIF [delivery_time_min] - [promised_time_min] <= 20 THEN "3. 10-20 min late"
ELSE "4. 20+ min late" END

Vehicle Type          // 4 couriers have no vehicle_type
IFNULL([vehicle_type], "unknown")

Restaurant (city)     // REQUIRED for the Top N ranking, see the warning below
[restaurant_name] + " (" + [city] + ")"
```

> **Warning: rank restaurants by `Restaurant (city)`, never by `restaurant_name`.**
> 65 of the 186 restaurants share their name with a restaurant in another city.
> Ranking by name alone merges them: "Royal Roll" would show 880,485 UAH instead of 577,724 (Kyiv) and
> "Lucky Pizzeria" 826,344 instead of 461,844 (Odesa).

For the heat map (3.7) use Weekday as a **discrete** date part of `order_date` and set Default Properties -> Date -> Start of week = Monday.

---

## 3.4 LOD expressions

```
First Order Date
{ FIXED [customer_id] : MIN(IF [status] = "delivered" THEN [order_datetime] END) }

New vs Returning      // row-level, delivered orders
IF [status] <> "delivered" THEN NULL
ELSEIF [order_datetime] = [First Order Date] THEN "New"
ELSE "Returning" END

Returning Share
SUM(IF [New vs Returning] = "Returning" THEN 1 ELSE 0 END) / [Delivered Orders]
```
View: Columns `MONTH(order_date)`, Rows `Returning Share` (line or 100% stacked bar by `New vs Returning`).

```
Orders per Customer
{ FIXED [customer_id] : COUNTD(IF [status] = "delivered" THEN [order_id] END) }

Orders per Customer Group
IF [Orders per Customer] = 1 THEN "1"
ELSEIF [Orders per Customer] = 2 THEN "2"
ELSEIF [Orders per Customer] <= 5 THEN "3-5"
ELSEIF [Orders per Customer] <= 10 THEN "6-10"
ELSEIF [Orders per Customer] > 10 THEN "10+"      // 10+ means 11 or more
END
```
View (histogram): Columns `Orders per Customer Group`, Rows `COUNTD([customer_id])`. Filter out Null (customers whose orders were all cancelled).

```
City Share of GMV     // optional (3.4.3)
SUM([GMV]) / { FIXED : SUM([GMV]) }
```
A FIXED expression ignores normal filters. When the city or period filter from 3.9 is active, the share still relates to the total of the whole dataset. This is correct for "share of total company GMV". If you want it to follow the period filter, right-click the Year/Period filter -> **Add to Context**.

### Why "delivered only" in both LODs
The SQL file (2.15) counts delivered orders, so Tableau matches it: 6,218 customers with at least one delivered order.

### Limitation to put in the chart caption (New vs Returning)
"First order" is the first order **inside the 2024-2025 data**. 1,099 of 7,000 customers signed up before 2024. In January 2024, 447 of the 614 orders marked "New" belong to customers who signed up earlier.
This is why the returning share jumps from 49.2% (Jan 2024) to 77.1% (Feb 2024): it is a data-window effect, not a behavior change. Add a note under the chart: "Returning share is understated in early 2024: history starts on 2024-01-01."

---

## 3.5 Parameters

Right-click in the data pane -> Create Parameter.

| | **Top N** | **Allowed lateness (min)** |
|---|---|---|
| Data type | Integer | Integer |
| Allowable values | Range | Range |
| Min / Max / Step | 5 / 20 / 1 | 0 / 15 / 1 |
| Current value | **10** | **0** |
| Used in | Top filter on `Restaurant (city)` | `Is Late` |

- **Top N filter:** drag `Restaurant (city)` to Filters -> Top tab -> By field -> **Top** `[Top N]` by `Sum` of `GMV`.
- Show both parameters (right-click -> Show Parameter). Keep `Allowed lateness (min)` visible on the "Delivery" dashboard (3.7).
- Default 0 must reproduce the SQL late share (28.87%).

---

## Control values (compare with Tableau; clean data, 54,899 orders)

| Field | Expected |
|---|---|
| `COUNTD(order_id)` | **54,899** |
| Delivered Orders | **52,655** |
| `SUM(GMV)` | **31,593,547** UAH |
| `SUM(Platform Revenue)` | **6,687,663.71** UAH (equals `SUM(platform_revenue (sheets))`) |
| AOV | **600.01** UAH |
| Cancel Rate | **4.09%** (2,244 cancelled) |

**Late Share by `Allowed lateness (min)`** (delivered orders):

| 0 | 1 | 2 | 5 | 10 | 15 |
|---|---|---|---|---|---|
| 28.87% | 25.49% | 22.33% | 14.49% | 6.24% | 2.59% |

**Lateness Group** (delivered): On time 37,456 | Up to 10 min 11,915 | 10-20 min 2,763 | 20+ min 521.

**Returning Share by month** (delivered): 2024-01 49.2% | 2024-02 77.1% | 2024-03 82.0% | 2024-06 84.9% | 2024-12 91.2% | 2025-01 90.3% | 2025-06 88.0% | 2025-12 93.9%. Overall 88.2%; `New` orders = 6,218.

**Orders per Customer Group** (customers with >=1 delivered order, total 6,218):

| 1 | 2 | 3-5 | 6-10 | 10+ |
|---|---|---|---|---|
| 1,705 | 667 | 1,292 | 1,048 | 1,506 |

**City Share of GMV:** Kyiv 40.33% | Lviv 17.29% | Odesa 15.39% | Kharkiv 14.05% | Dnipro 12.93%.

**Top 10 restaurants by GMV (Top N = 10):**

| # | Restaurant (city) | GMV, UAH |
|---|---|---|
| 1 | Big Patty (Kyiv) | 688,886 |
| 2 | Little Maki (Dnipro) | 685,884 |
| 3 | Royal Roll (Kyiv) | 577,724 |
| 4 | Lucky Salad (Dnipro) | 567,449 |
| 5 | Green Noodle (Kyiv) | 556,794 |
| 6 | Golden Sushi (Kyiv) | 530,149 |
| 7 | Lucky Khachapuri (Kyiv) | 504,840 |
| 8 | Fresh Patty (Lviv) | 477,267 |
| 9 | Lucky Pizzeria (Odesa) | 461,844 |
| 10 | Happy Maki (Kharkiv) | 414,114 |

**Marketing spend (relationship check):** `SUM(spend_uah)` by channel must be google_ads 526,250 | instagram 464,930 | tiktok 335,150 | referral 73,300 (total 1,399,630). If a channel shows a larger number, the relationship duplicates rows: remove the `marketing_spend` relationship to `clean_orders` and use `result_final_kp5.csv` for the CAC sheet (3.8).
