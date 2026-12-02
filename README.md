# YizhaPoruch: food delivery analytics (2024-2025)

Final project of the Data Analytics program, Deutsche Tech Akademie. The analysis answers the management's key questions about orders, revenue, delivery speed, customers, marketing and promo codes for a food delivery service working in five Ukrainian cities.

## Task

The company gave raw data for 2024-2025 and eight key questions. Questions 1-7 are answered in SQL and Tableau; Python adds the statistical tests (Block 4) and a delivery time prediction model (Block 5, question 8).

| # | Key question | Where answered |
|---|---|---|
| 1 | How did orders, revenue and average order value change? Is there seasonality? | SQL, Tableau |
| 2 | Which cities, cuisines and restaurants bring the most money? | SQL, Tableau |
| 3 | What affects delivery time and late share: distance, weather, hour, vehicle? | SQL, Tableau |
| 4 | How do lateness and weather relate to ratings and cancellations? | SQL, Tableau |
| 5 | Which acquisition channels bring the most valuable customers and what does one customer cost? | SQL, Tableau |
| 6 | Do promo codes work? | SQL, Tableau |
| 7 | Should the new checkout be launched for everyone (A/B test)? | SQL, Python (significance tested) |

## Data

Period: 01.01.2024 - 31.12.2025. All amounts in UAH. Full column descriptions: [docs/data_dictionary.md](docs/data_dictionary.md). ER diagram: [docs/er_diagram.png](docs/er_diagram.png).

| Table | Rows (raw) | Content |
|---|---|---|
| orders | 55,078 | one row per order |
| customers | 7,025 | customers |
| restaurants | 186 | partner restaurants |
| couriers | 375 | couriers |
| cities | 5 | cities with coordinates |
| weather_daily | 3,798 | daily weather per city |
| marketing_spend | 480 | spend by month, city and channel |
| ab_test_sessions | 32,000 | checkout A/B test sessions, 15.10-30.11.2025 |
| new_orders | 300 | January 2026 orders for the prediction task (Python, Block 5) |

The city of an order is the city of its restaurant (orders has no city column). Weather is joined by restaurant city and order date.

### Data quality: problem, rows, solution

All decisions are recorded in `spreadsheets/change_log.csv` (21 entries). Clean result: **orders 54,899 rows, customers 7,000 rows**.

| Problem | Rows | Solution |
|---|---|---|
| Fully duplicated orders (same order_id) | 140 | removed, 55,078 -> 54,938 |
| Payment method written in 16 variants (CARD, Card, Apple_pay ...) | 600 | `LOWER(TRIM())`, 4 values left |
| Negative discount (sign flipped) | 6 | absolute value; `subtotal_check = 0` for all rows after the fix |
| Impossible distance (0 km or over 50 km) | 20 | blanked, rows removed |
| Impossible delivery time (negative or over 300 min) | 19 | blanked, rows removed |
| Delivered orders with impossible distance or time | 39 | removed, 54,938 -> 54,899 (same row set in Sheets, SQL, Tableau) |
| IQR outliers in delivery time and order amount | 3,064 | flagged `is_outlier = 1`, kept (real events such as slow snow deliveries) |
| `commission_rate` stored as text (15.0%) | 54,899 | converted to a number (0.15) |
| Duplicated customers | 25 | removed, 7,025 -> 7,000 |
| City written in 18 variants (Kiev, KYIV, Odessa, Lvov, Dnepr ...) | 212 | mapped to 5 cities |
| Missing gender | 560 | replaced with `unknown` |
| Impossible age (0, 2, 7, 99, 120, 150) | 6 | blanked; 386 blank ages kept |
| Blank courier_id | 344 | kept: cancelled orders, reason `courier_not_found` |
| No weather for an order | 163 | `LEFT JOIN` keeps them (INNER JOIN would lose 156 delivered orders and 91,406 UAH GMV) |
| 4 couriers without vehicle_type | 548 delivered orders | kept as `unknown` |
| Raw customers duplicated after JOIN | +195 rows | `customers_clean` is used; row count stays 54,899 |

Blank promo_code, cancel_reason, prep/delivery time and customer_rating are normal and kept.

### Metric definitions

All revenue metrics use `status = 'delivered'`.

- **GMV** = sum of `total_uah`.
- **AOV** = GMV / delivered orders.
- **Platform revenue** = `subtotal_uah * commission_rate + delivery_fee_uah - discount_uah`.
- **Cancel rate** = cancelled / all orders.
- **Late share** = delivered orders with `delivery_time_min > promised_time_min + allowed lateness` / delivered orders.
- **CAC** = channel spend 2024-2025 / customers of this channel registered in 2024-2025.

## Key questions and answers

Full queries with comments: `sql/03_key_questions.sql`. Results: `spreadsheets/sql_results/result_final_kp1.csv` ... `result_final_kp7.csv`.

1. **Growth and seasonality.** GMV grew by 60.8% (12.11 -> 19.48 million UAH), delivered orders by 61.0%; the average order value did not change (~600 UAH). Orders peak in Q4 (December 2025: 4,067) and dip in summer (2025 low: July, 2,283). Year-over-year growth is slowing: from +124.1% in January 2025 to +42.5% in December.
2. **Where the money comes from.** Kyiv gives 40.9% of platform revenue (2.73 million UAH) with 37.6% of restaurants (70 of 186). Pizza and Sushi bring 22.5% of platform revenue each. 80% of GMV comes from 103 of 186 restaurants; the 80/20 rule does not hold.
3. **What slows deliveries.** All four factors matter. Snow: 42.6 min and 48.2% late (clear: 36.6 min, 25.0%). Bike: 40.9 min and 41.4% late (scooter: 34.8 min, 18.8%). The worst case is a bike in snow: 48.7 min and 71.8% late. Peak hours (12-13, 18-20): 38.7% late vs 19.6% off-peak. Distance: 31.0 / 35.7 / 42.3 / 53.8 min for 0-2 / 2-4 / 4-6 / 6+ km.
4. **Ratings and cancellations.** The rating falls from 4.51 (on time) to 3.45 (up to 10 min late), 3.07 (10-20 min) and 2.56 (over 20 min). Cancellations: 6.50% in snow vs 3.96% in clear weather; rain (4.04%) is close to clear weather.
5. **Channels and CAC.** Referral is the most valuable: 1,551 UAH revenue per customer at CAC 100 UAH (15.5x). TikTok is the least efficient: 365 UAH revenue per customer vs CAC 414 UAH (-49 UAH per customer, payback 0.88). Organic gives 1,093 UAH per customer at no spend; Google Ads 974 vs 403; Instagram 649 vs 366.
6. **Promo codes.** The basket with a promo is slightly higher (593-624 UAH vs 586 without), but platform revenue per order is much lower: WELCOME20 41 UAH, FRIDAY15 53, SUMMER10 85, FREEDEL 118 vs 140 without a promo. Of 3,472 WELCOME20 customers, 71.2% came back, versus 74.3% of customers whose first order had a different promo or none. This is correlation: customers chose whether to use the code. In Python, FRIDAY15 orders have a higher subtotal than other Friday orders (624 vs 591 UAH, p = 0.0002), but this is an association, not proof that the promo causes bigger baskets (notebook section 4.16).
7. **New checkout (A/B).** Conversion 12.42% (treatment) vs 11.20% (control): +1.22 pp, +10.9% relative; median checkout time 70 s vs 83 s; average order value 569 vs 577 UAH. Groups are similar in size (16,198 vs 15,802 sessions). Python tests: the conversion difference is significant (chi-square, p = 0.0007; 95% CI +0.5 to +1.9 pp), checkout time is shorter (Mann-Whitney, p < 1e-100), order value does not differ (Welch t-test, p = 0.40). By platform only iOS is significant after Bonferroni correction (+2.0 pp, p = 0.0004); Android (+0.5 pp) and Web (+1.3 pp) are not significant separately. At the test's traffic (about 20,700 sessions per month) the effect is about +250 orders per month.

## Tools

- **Google Sheets**: cleaning and change log ([online spreadsheet](https://docs.google.com/spreadsheets/d/11iCQyjfTUOg9wiNZAECdPzBJMZEaskXFQSQwHufF_Sw/edit?usp=sharing); exported CSV copies in `spreadsheets/`).
- **SQL (SQLite)**: quality checks, CTEs, window functions, answers to key questions (`sql/`).
- **Tableau Public**: three dashboards and a Story (`tableau/`).
- **Python** (pandas, scipy, scikit-learn, XGBoost): EDA and statistical tests (`notebooks/01_eda_tests.ipynb`), delivery time model (`notebooks/02_model.ipynb`).

### Tableau

- Dashboards: **Business Overview** (questions 1-2), **Delivery** (questions 3-4), **Customers & Marketing** (questions 5-6), and a Recommendations page; all fixed size 1366 x 768.
- Data model: relationships (not joins) between clean orders, clean customers, restaurants, couriers, cities, weather_daily and marketing_spend. CAC per channel comes from the SQL result (`spreadsheets/sql_results/result_final_kp5.csv`), a separate data source that dashboard filters do not affect.
- Calculated fields: GMV, Platform Revenue, AOV, Cancel Rate, Is Late, Late Share, Distance Group, Lateness Group, New vs Returning, YoY tiles. Field list: `tableau/fields_and_parameters.md`.
- LOD expressions: first order date per customer (`{ FIXED [customer_id] : MIN(...) }`) for New vs Returning, delivered orders per customer for the histogram, city share of GMV.
- Parameters: **Top N** (5-20) for the restaurant ranking and **Allowed lateness (min)** (0-15) for the "what if lateness starts at X minutes" scenario.
- Interactivity: City and Period filters, a filter action from the city map to the restaurant and cuisine charts, a filter action from the weather table to the delivery charts, tooltips.

## Repository structure

```
final-project/
├── README.md
├── data/                      provided dataset (8 CSV files)
├── docs/
│   ├── data_dictionary.md     columns, types, meanings, calculated fields
│   └── er_diagram.png         table relationships
├── sql/
│   ├── 01_load.sql            create tables and load data
│   ├── 02_quality_checks.sql  data quality checks and cleaning
│   └── 03_key_questions.sql   queries for the key questions
├── tableau/
│   ├── dashboard.twbx         Tableau workbook (3 dashboards + Story)
│   └── fields_and_parameters.md
├── presentation/
│   ├── index.html             reveal.js presentation, 24 slides (F = fullscreen, S = speaker notes)
│   ├── presentation.pdf       PDF copy as a fallback
│   ├── tableau_embed.html     embed code of the Tableau Public Story
│   ├── assets/                styles, charts, fonts, images, QR codes
│   └── reveal/                reveal.js, local copy (works offline)
├── spreadsheets/
│   ├── clean_orders.csv       cleaned orders (Google Sheets export)
│   ├── clean_customers.csv
│   ├── change_log.csv         every cleaning decision
│   └── sql_results/           results of the key-question queries
└── notebooks/                 Python task
    ├── 01_eda_tests.ipynb     EDA and statistical tests
    ├── 02_model.ipynb         delivery time model
    ├── predictions.csv        predictions for 300 new orders
    └── requirements.txt
```

## Python task (optional)

- **Block 4** (`notebooks/01_eda_tests.ipynb`): 10 hypothesis tests at alpha = 0.05 with H0/H1, test choice, p-value and business conclusion; the notebook also writes `tests_summary.csv`. Significant: late orders get lower ratings (4.51 vs 3.35), snow and rain slow deliveries (+6 and +3 min), snow raises cancellations (6.5% vs about 4%), distance and delivery time correlate (r = 0.58), FRIDAY15 and loyalty members have higher values (associations only).
- **Block 5** (`notebooks/02_model.ipynb`): target `delivery_time_min`, time split (train until 30 Sep 2025, test Oct-Dec 2025), no leakage (`prep_time_min`, rating and tip excluded). Test MAE: mean 8.9 min, promised time 8.5, linear regression 4.50, Ridge 4.50, LASSO 4.50, **XGBoost 4.18** (R2 0.79). Main drivers: distance, restaurant preparation time, bike, peak hours, snow. For 300 January 2026 orders, 87 (29%) are predicted late.
- Run: `pip install -r notebooks/requirements.txt`, then Restart & Run All in `notebooks/` (the notebooks read `../data/`).

- Predictions for the 300 new orders: `notebooks/predictions.csv`.

## Business recommendations

1. **Rebalance marketing spend.** TikTok loses 49 UAH per customer; move budget to referral (CAC 100, 15.5x) and test Google Ads (2.4x) and Instagram (1.8x).
2. **Add courier capacity at peak hours.** About 38-39% of orders are late at 12-13h and 18-20h; Kyiv is the worst city (33% late).
3. **Create a snow protocol.** Bike couriers need 48.7 min in snow vs 39.3 in clear weather and cancellations rise to 6.5%; route long-distance orders to car couriers (+3 min only) and extend the promised time.
4. **Set promised time by distance.** Median time grows from 31 min (0-2 km) to 52 min (6+ km); a 5-minute tolerance alone would halve the late share (29% -> 14%).
5. **Review WELCOME20.** The most used promo (3,472 orders) lowers the average check to 520 UAH (610 without promo) and costs 355,840 UAH in discounts.
6. **Roll out the new checkout, starting with iOS.** Conversion is +1.22 pp (p < 0.001), checkout is 13 seconds faster, order value does not drop; keep monitoring Android and Web, where the effect is not confirmed separately.
7. **Show a predicted delivery time instead of the current promise.** The XGBoost model has a test MAE of 4.2 min vs 8.5 min for the promised time and flags about 7 of 10 late orders in advance.

## Limitations and next steps

- Results show associations, not causes (for example, why Kyiv is late needs a separate analysis).
- The dataset starts in January 2024, so the first months overstate "new" customers in the New vs Returning chart.
- 163 orders have no weather data; the "no data" weather group is too small for conclusions.
- Night hours (0-5h) have very few orders, so shares there are noisy.
- Promo (FRIDAY15) and loyalty effects are associations; they need an experiment to prove causality (notebook 4.16).
- The A/B test ran about 7 weeks and one customer can appear in several sessions.
- The model does not see traffic or the live kitchen queue (about 4 minutes of error remain) and uses the weather of the day, not of the hour; it should be checked in a small A/B test before use.
- Next steps: retention by cohort, a promo experiment, retraining the model every few months.

## Links

- Dashboard (Tableau Public): https://public.tableau.com/app/profile/oleh.handzia/viz/Yizha_Poruch/Story1
- Presentation: `presentation/index.html`, open it in a browser (internet is needed only for the live Tableau slide). PDF copy: `presentation/presentation.pdf`
- Google Sheets (cleaning and change log): https://docs.google.com/spreadsheets/d/11iCQyjfTUOg9wiNZAECdPzBJMZEaskXFQSQwHufF_Sw/edit?usp=sharing
- Tableau workbook: `tableau/dashboard.twbx`
- Embed code of the Story (for the HTML presentation): `presentation/tableau_embed.html`
