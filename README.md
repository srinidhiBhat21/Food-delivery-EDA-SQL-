
# 🍔 Food Delivery SQL EDA — Bengaluru 2025

An end-to-end **Exploratory Data Analysis (EDA) project in MySQL** on **22,800+ food-delivery orders** across 10 Bengaluru areas.
It goes from raw, messy data to clear business insights: database setup, data-quality checks, cleaning, KPIs, time trends, customer behaviour, restaurant performance, delivery operations, payments and discounts, all written in **pure SQL**.

---

## 📌 Business Questions

1. How is the business performing: orders, revenue, AOV, cancellations, ratings?
2. When do customers order: which months, days and hours?
3. Who are the most valuable customers, and how concentrated is revenue?
4. Which cuisines and restaurants drive revenue? Does rating matter?
5. What slows deliveries down, and how does that affect ratings and cancellations?
6. Do discounts actually increase basket size?

---

## 🗂️ Dataset & Schema

Four related tables covering **January–December 2025**:

| Table | Rows | Key columns |
|---|---|---|
| `orders` | 22,837 | order_id, customer_id, restaurant_id, partner_id, order_datetime, order_value, discount, delivery_fee, payment_method, order_status, delivery_time_mins, customer_rating |
| `customers` | 3,000 | customer_id, customer_name, gender, age, area, signup_date |
| `restaurants` | 150 | restaurant_id, restaurant_name, cuisine, area, rating, avg_cost_for_two |
| `delivery_partners` | 200 | partner_id, partner_name, vehicle_type, join_date |

```
customers ─────────┐
restaurants ───────┼───< orders
delivery_partners ─┘
```

> The dataset is synthetic but modelled on real food-delivery patterns. It deliberately includes **dirty data** (duplicate rows, inconsistent text, NULLs) to practise real-world cleaning.

---

## 🛠️ Project Workflow

| # | Stage | What I did | SQL concepts |
|---|---|---|---|
| 1 | **Database setup** | Created the database and 4 tables, then loaded 26K+ rows | `CREATE DATABASE`, `CREATE TABLE`, `INSERT` |
| 2 | **Data profiling** | Checked row counts, samples, date range and category values | `COUNT`, `UNION ALL`, `MIN/MAX`, `DATEDIFF` |
| 3 | **Data quality checks** | Checked NULLs, duplicates, case problems, messy text and impossible values | `GROUP BY … HAVING`, `CAST AS BINARY`, subqueries |
| 4 | **Data cleaning** | Fixed area names, removed duplicates, standardised payment methods, added calculated columns | `UPDATE … JOIN`, `CREATE TABLE AS SELECT`, `CASE`, `ALTER TABLE` |
| 5 | **KPIs** | Calculated revenue, AOV, cancellation rate, delivery time and rating | Conditional aggregation |
| 6 | **Time trends** | Analysed monthly revenue with MoM %, weekday patterns and peak hours | CTE, `LAG()`, `SUM() OVER()` |
| 7 | **Customer analysis** | Studied repeat behaviour, the Pareto 80/20 split, top spenders, age groups and areas | `NTILE()`, `JOIN`s |
| 8 | **Restaurant analysis** | Compared cuisine share, top restaurants, the best restaurant per cuisine, and rating vs demand | `RANK() OVER (PARTITION BY)`, `LEFT JOIN` |
| 9 | **Delivery operations** | Measured the monsoon effect, same vs cross-area deliveries, speed vs rating, and vehicle type | Multi-table `JOIN`s, `CASE` buckets |
| 10 | **Payments & discounts** | Looked at payment mix, discount impact and the free-delivery threshold | Aggregations, `CASE` |

---

## 🧹 Data Cleaning Summary

| Issue found | Count | Fix |
|---|---|---|
| Duplicate order rows | 40 | Removed with `SELECT DISTINCT` into `orders_clean` |
| Payment methods in lowercase (`upi` vs `UPI`) | 694 | Standardised with `CASE LOWER(...)` |
| Area names in CAPS or with extra spaces | 106 | `UPDATE … JOIN` on `LOWER(TRIM())` to the clean names |
| NULL delivery times | 1,322 | Confirmed they were all cancelled orders, so kept as valid NULLs |
| NULL ratings | Many | Unrated orders, so excluded from rating averages |

> 💡 **Lesson:** MySQL compares text **case-insensitively**, so `GROUP BY` hides `upi` vs `UPI`. I used `CAST(... AS BINARY)` to expose the problem.

---

## 📊 Key KPIs

| Total orders | Delivered | Revenue | Avg order value | Cancellation rate | Avg delivery time | Avg rating |
|---|---|---|---|---|---|---|
| 22,797 | 21,459 | ₹68.96 L | ₹321 | 5.9% | 40.1 min | 4.11 ⭐ |

---

## 🔍 Key Insights

### 📈 Growth & timing
1. **Revenue grew 2.5× in a year**, from ₹3.5 L in January to ₹9.0 L in December.
2. **Weekends get ~35% more orders per day** than weekdays (~77 vs ~57).
3. **Lunch and dinner make up 65% of all orders.** **8 PM** is the busiest hour of the day.

### 👥 Customers
4. **The top 20% of customers bring in 51% of revenue**, a classic Pareto pattern.
5. **Koramangala** is the highest-revenue area (₹10.6 L).

### 🍕 Restaurants
6. **Pizza earns the most revenue (20.5%)** because of its high AOV (₹510). **Chinese gets the most orders**, but at a lower AOV (₹297).
7. **Rating drives demand.** Restaurants rated 4.5+ get **8× more orders** than those below 3.5 (323 vs 40 per restaurant).

### 🛵 Delivery operations
8. **The monsoon (June–August) adds ~6 minutes per delivery** and **almost doubles cancellations** (from ~4.7% to ~9.2%).
9. **Slow delivery hurts ratings.** Orders over 45 minutes average **3.57⭐**, compared with **4.47⭐** for 26–35 minutes, and get **25× more 1–2 star ratings**.
10. **Cross-area deliveries take 7 minutes longer** and are cancelled more often (6.1% vs 3.7%). Bicycle partners are ~4.5 minutes slower than motorised ones.

### 💸 Payments & discounts
11. **Discounts don't increase basket size.** Discounted and full-price orders have the same food value (₹330 vs ₹327), yet **₹7.3 L** was given away.
12. **2,481 orders fall just below the ₹499 free-delivery threshold**, an easy opportunity to raise AOV.
13. **UPI handles 52% of all payments.**

---

## 💡 Recommendations

- 🌧️ Add more riders and send proactive delay alerts during the **monsoon** and at **8 PM peaks**.
- 📍 Prioritise **same-area restaurants** in recommendations to cut delivery time and cancellations.
- 🎯 Replace blanket discounts with **targeted offers** for high-value and lapsing customers.
- ⭐ Promote highly rated restaurants, and support low-rated ones to improve.
- 🛒 Test an **"add ₹X more for free delivery"** nudge for baskets between ₹400 and ₹498.

---

## 📚 What I Learned

- Designing a **relational schema** and joining 4 tables together
- Finding **dirty data** in SQL: duplicates, case-sensitivity traps, messy text, NULL logic
- Cleaning data with `UPDATE … JOIN`, `CASE` and `CREATE TABLE AS SELECT`
- **Window functions**: `LAG()` for MoM growth, `RANK()` for top-per-group, `NTILE()` for Pareto, `SUM() OVER()` for % of total
- **CTEs** to break complex questions into readable steps
- **Conditional aggregation** like `SUM(status = 'Delivered')` for KPIs in a single query
- Turning query results into **business recommendations**

---

## 🙋 About Me

🔗 [LinkedIn](https://www.linkedin.com/in/srinidhi--bhat/) 
