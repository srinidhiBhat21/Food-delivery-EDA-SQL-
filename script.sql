USE food_delivery;

-- Explore, clean and analyse
--  GET TO KNOW THE DATA
--  How many rows are in each table?
SELECT 'customers' AS table_name, COUNT(*) AS total_rows FROM customers
UNION ALL SELECT 'restaurants', COUNT(*) FROM restaurants
UNION ALL SELECT 'delivery_partners', COUNT(*) FROM delivery_partners
UNION ALL SELECT 'orders', COUNT(*) FROM orders;

-- Look at a few sample orders
SELECT * FROM orders LIMIT 10;

--  What period does the data cover?
SELECT MIN(order_datetime) AS first_order,
       MAX(order_datetime) AS last_order,
       DATEDIFF(MAX(order_datetime), MIN(order_datetime)) + 1 AS days_covered
FROM orders;


-- What values do the category columns contain?
SELECT order_status, COUNT(*) AS orders FROM orders GROUP BY order_status;
SELECT payment_method, COUNT(*) AS orders FROM orders GROUP BY payment_method ORDER BY orders DESC;
SELECT area, COUNT(*) AS customers FROM customers GROUP BY area ORDER BY area;   -- notice the messy duplicates

--  DATA QUALITY CHECKS & CLEANING
-- 3.1 Missing values in orders
SELECT
    SUM(customer_id IS NULL)        AS null_customer,
    SUM(order_value IS NULL)        AS null_value,
    SUM(delivery_time_mins IS NULL) AS null_delivery_time,
    SUM(customer_rating IS NULL)    AS null_rating
FROM orders;

-- Are the NULL delivery times only for cancelled orders? (they should be)
SELECT order_status,
       SUM(delivery_time_mins IS NULL) AS null_delivery_time,
       COUNT(*) AS orders
FROM orders GROUP BY order_status;


-- Duplicate orders: same order_id appearing more than once
SELECT order_id, COUNT(*) AS times_found
FROM orders
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY order_id
LIMIT 10;
SELECT COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows FROM orders;

SELECT DISTINCT payment_method, COUNT(*) OVER () AS lowercase_rows
FROM orders
WHERE CAST(payment_method AS BINARY) = CAST(LOWER(payment_method) AS BINARY);

-- Inconsistent text: customer areas in CAPITALS or with extra spaces
SELECT area, COUNT(*) AS customers
FROM customers
WHERE CAST(area AS BINARY) NOT IN (SELECT DISTINCT CAST(area AS BINARY) FROM restaurants)
GROUP BY area
ORDER BY customers DESC;

-- Sanity checks: impossible values
SELECT
    SUM(order_value <= 0)                AS bad_value,
    SUM(discount > order_value)          AS discount_more_than_value,
    SUM(customer_rating NOT BETWEEN 1 AND 5) AS bad_rating,
    SUM(delivery_time_mins < 0)          AS negative_delivery_time
FROM orders;



-- ---------- CLEANING ----------
SET SQL_SAFE_UPDATES = 0;  

-- Fix customer areas: match them to the clean names used in restaurants
UPDATE customers c
JOIN (SELECT DISTINCT area FROM restaurants) r
  ON LOWER(TRIM(c.area)) = LOWER(r.area)
SET c.area = r.area;

-- Build a clean orders table: remove duplicates, standardise payment method, and add useful calculated columns
DROP TABLE IF EXISTS orders_clean;
CREATE TABLE orders_clean AS
SELECT DISTINCT
    order_id, customer_id, restaurant_id, partner_id, order_datetime,
    order_value, discount, delivery_fee,
    CASE LOWER(payment_method)
        WHEN 'upi'              THEN 'UPI'
        WHEN 'credit card'      THEN 'Credit Card'
        WHEN 'debit card'       THEN 'Debit Card'
        WHEN 'cash on delivery' THEN 'Cash on Delivery'
        WHEN 'wallet'           THEN 'Wallet'
    END                                         AS payment_method,
    order_status, delivery_time_mins, customer_rating,
    order_value - discount + delivery_fee       AS net_amount,   -- what the customer paid
    DATE(order_datetime)                        AS order_date,
    MONTH(order_datetime)                       AS order_month,
    DAYNAME(order_datetime)                     AS order_day,
    HOUR(order_datetime)                        AS order_hour
FROM orders;

ALTER TABLE orders_clean ADD PRIMARY KEY (order_id);

-- Verify the cleaning worked
SELECT COUNT(*) AS clean_rows, COUNT(DISTINCT order_id) AS unique_orders FROM orders_clean;
SELECT payment_method, COUNT(*) FROM orders_clean GROUP BY payment_method;
SELECT COUNT(DISTINCT area) AS distinct_areas FROM customers;  



-- Overall business summary
SELECT
    COUNT(*)                                                         AS total_orders,
    SUM(order_status = 'Delivered')                                  AS delivered_orders,
    ROUND(100 * AVG(order_status = 'Cancelled'), 2)                  AS cancellation_rate_pct,
    SUM(CASE WHEN order_status = 'Delivered' THEN net_amount END)    AS revenue_inr,
    ROUND(AVG(CASE WHEN order_status = 'Delivered' THEN net_amount END), 0) AS avg_order_value,
    COUNT(DISTINCT customer_id)                                      AS active_customers,
    ROUND(AVG(delivery_time_mins), 1)                                AS avg_delivery_mins,
    ROUND(AVG(customer_rating), 2)                                   AS avg_rating
FROM orders_clean;


--  Monthly orders and revenue, with month-on-month growth (window function LAG)
WITH monthly AS (
    SELECT order_month,
           MONTHNAME(MIN(order_date)) AS month_name,
           COUNT(*) AS orders,
           SUM(CASE WHEN order_status = 'Delivered' THEN net_amount END) AS revenue
    FROM orders_clean
    GROUP BY order_month
)
SELECT order_month, month_name, orders, revenue,
       ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY order_month))
             / LAG(revenue) OVER (ORDER BY order_month), 1) AS revenue_mom_pct
FROM monthly
ORDER BY order_month;



--  Which day of the week gets the most orders?
SELECT order_day,
       COUNT(*) AS orders,
       ROUND(COUNT(*) / COUNT(DISTINCT order_date), 1) AS avg_orders_per_day
FROM orders_clean
GROUP BY order_day
ORDER BY avg_orders_per_day DESC;

-- Peak hours: orders by meal time
SELECT
    CASE
        WHEN order_hour BETWEEN 6  AND 10 THEN '1. Breakfast (6-11)'
        WHEN order_hour BETWEEN 11 AND 15 THEN '2. Lunch (11-16)'
        WHEN order_hour BETWEEN 16 AND 18 THEN '3. Evening snacks (16-19)'
        WHEN order_hour BETWEEN 19 AND 22 THEN '4. Dinner (19-23)'
        ELSE '5. Late night (23-6)'
    END AS meal_slot,
    COUNT(*) AS orders,
    ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_orders
FROM orders_clean
GROUP BY meal_slot
ORDER BY meal_slot;

-- Busiest single hours
SELECT order_hour, COUNT(*) AS orders
FROM orders_clean
GROUP BY order_hour
ORDER BY orders DESC
LIMIT 5;


--  One-time vs repeat customers
WITH cust_orders AS (
    SELECT customer_id, COUNT(*) AS orders
    FROM orders_clean WHERE order_status = 'Delivered'
    GROUP BY customer_id
)
SELECT
    CASE WHEN orders = 1 THEN '1 order'
         WHEN orders BETWEEN 2 AND 5 THEN '2-5 orders'
         WHEN orders BETWEEN 6 AND 20 THEN '6-20 orders'
         ELSE '20+ orders' END AS customer_type,
    COUNT(*) AS customers,
    SUM(orders) AS total_orders
FROM cust_orders
GROUP BY customer_type
ORDER BY MIN(orders);

--  Pareto check: what share of revenue comes from the top 20% of customers?
WITH cust_rev AS (
    SELECT customer_id, SUM(net_amount) AS revenue
    FROM orders_clean WHERE order_status = 'Delivered'
    GROUP BY customer_id
),
ranked AS (
    SELECT revenue, NTILE(5) OVER (ORDER BY revenue DESC) AS quintile
    FROM cust_rev
)
SELECT quintile,
       COUNT(*) AS customers,
       SUM(revenue) AS revenue,
       ROUND(100 * SUM(revenue) / (SELECT SUM(revenue) FROM cust_rev), 1) AS pct_of_revenue
FROM ranked
GROUP BY quintile
ORDER BY quintile;

--  Top 10 customers by spend
SELECT c.customer_id, c.customer_name, c.area,
       COUNT(*) AS orders, SUM(o.net_amount) AS total_spent
FROM orders_clean o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'Delivered'
GROUP BY c.customer_id, c.customer_name, c.area
ORDER BY total_spent DESC
LIMIT 10;

--  Orders and spend by age group
SELECT
    CASE WHEN c.age < 25 THEN '18-24'
         WHEN c.age < 35 THEN '25-34'
         WHEN c.age < 45 THEN '35-44'
         ELSE '45+' END AS age_group,
    COUNT(DISTINCT c.customer_id) AS customers,
    COUNT(*) AS orders,
    ROUND(AVG(o.net_amount), 0) AS avg_order_value
FROM orders_clean o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'Delivered'
GROUP BY age_group
ORDER BY age_group;

--  Which areas order the most?
SELECT c.area, COUNT(*) AS orders, SUM(o.net_amount) AS revenue
FROM orders_clean o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'Delivered'
GROUP BY c.area
ORDER BY revenue DESC;

--  Cuisine performance
SELECT r.cuisine,
       COUNT(*) AS orders,
       SUM(o.net_amount) AS revenue,
       ROUND(100 * SUM(o.net_amount) / SUM(SUM(o.net_amount)) OVER (), 1) AS pct_revenue,
       ROUND(AVG(o.net_amount), 0) AS avg_order_value
FROM orders_clean o
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
WHERE o.order_status = 'Delivered'
GROUP BY r.cuisine
ORDER BY revenue DESC;

-- Top 10 restaurants by revenue
SELECT r.restaurant_name, r.cuisine, r.area, r.rating,
       COUNT(*) AS orders, SUM(o.net_amount) AS revenue
FROM orders_clean o
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
WHERE o.order_status = 'Delivered'
GROUP BY r.restaurant_id, r.restaurant_name, r.cuisine, r.area, r.rating
ORDER BY revenue DESC
LIMIT 10;

-- Best restaurant in each cuisine (window function RANK)
WITH rest_rev AS (
    SELECT r.cuisine, r.restaurant_name, SUM(o.net_amount) AS revenue,
           RANK() OVER (PARTITION BY r.cuisine ORDER BY SUM(o.net_amount) DESC) AS rnk
    FROM orders_clean o
    JOIN restaurants r ON r.restaurant_id = o.restaurant_id
    WHERE o.order_status = 'Delivered'
    GROUP BY r.cuisine, r.restaurant_name
)
SELECT cuisine, restaurant_name, revenue
FROM rest_rev WHERE rnk = 1
ORDER BY revenue DESC;

-- Do higher-rated restaurants get more orders?
SELECT
    CASE WHEN r.rating >= 4.5 THEN '4.5+'
         WHEN r.rating >= 4.0 THEN '4.0-4.4'
         WHEN r.rating >= 3.5 THEN '3.5-3.9'
         ELSE 'Below 3.5' END AS rating_band,
    COUNT(DISTINCT r.restaurant_id) AS restaurants,
    COUNT(o.order_id) AS orders,
    ROUND(COUNT(o.order_id) / COUNT(DISTINCT r.restaurant_id), 0) AS orders_per_restaurant
FROM restaurants r
LEFT JOIN orders_clean o ON o.restaurant_id = r.restaurant_id
GROUP BY rating_band
ORDER BY MIN(r.rating) DESC;

-- 7.5 Restaurants with zero orders all year 
SELECT r.restaurant_id, r.restaurant_name, r.cuisine, r.rating
FROM restaurants r
LEFT JOIN orders_clean o ON o.restaurant_id = r.restaurant_id
WHERE o.order_id IS NULL;

-- DELIVERY OPERATIONS

-- Average delivery time by month (look for the monsoon effect)
SELECT order_month, MONTHNAME(MIN(order_date)) AS month_name,
       ROUND(AVG(delivery_time_mins), 1) AS avg_delivery_mins,
       ROUND(100 * AVG(order_status = 'Cancelled'), 1) AS cancel_rate_pct
FROM orders_clean
GROUP BY order_month
ORDER BY order_month;

-- Same-area vs cross-area deliveries
SELECT CASE WHEN c.area = r.area THEN 'Same area' ELSE 'Different area' END AS delivery_type,
       COUNT(*) AS orders,
       ROUND(AVG(o.delivery_time_mins), 1) AS avg_delivery_mins,
       ROUND(100 * AVG(o.order_status = 'Cancelled'), 1) AS cancel_rate_pct
FROM orders_clean o
JOIN customers c   ON c.customer_id = o.customer_id
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
GROUP BY delivery_type;

-- Slow deliveries hurt ratings
SELECT
    CASE WHEN delivery_time_mins <= 25 THEN '1. Under 25 min'
         WHEN delivery_time_mins <= 35 THEN '2. 26-35 min'
         WHEN delivery_time_mins <= 45 THEN '3. 36-45 min'
         ELSE '4. Over 45 min' END AS delivery_speed,
    COUNT(*) AS orders,
    ROUND(AVG(customer_rating), 2) AS avg_rating,
    ROUND(100 * AVG(customer_rating <= 2), 1) AS pct_bad_ratings
FROM orders_clean
WHERE order_status = 'Delivered'
GROUP BY delivery_speed
ORDER BY delivery_speed;

-- Delivery time by vehicle type
SELECT p.vehicle_type,
       COUNT(DISTINCT p.partner_id) AS partners,
       COUNT(*) AS deliveries,
       ROUND(AVG(o.delivery_time_mins), 1) AS avg_delivery_mins
FROM orders_clean o
JOIN delivery_partners p ON p.partner_id = o.partner_id
WHERE o.order_status = 'Delivered'
GROUP BY p.vehicle_type
ORDER BY avg_delivery_mins;

-- Top 5 delivery partners (min 100 deliveries) by speed
SELECT p.partner_id, p.partner_name, p.vehicle_type,
       COUNT(*) AS deliveries,
       ROUND(AVG(o.delivery_time_mins), 1) AS avg_delivery_mins,
       ROUND(AVG(o.customer_rating), 2) AS avg_rating
FROM orders_clean o
JOIN delivery_partners p ON p.partner_id = o.partner_id
WHERE o.order_status = 'Delivered'
GROUP BY p.partner_id, p.partner_name, p.vehicle_type
HAVING COUNT(*) >= 100
ORDER BY avg_delivery_mins
LIMIT 5;

--  PAYMENTS & DISCOUNTS

-- Payment method mix
SELECT payment_method,
       COUNT(*) AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_orders,
       ROUND(100 * AVG(order_status = 'Cancelled'), 1) AS cancel_rate_pct
FROM orders_clean
GROUP BY payment_method
ORDER BY orders DESC;

-- Discounted vs full-price orders
SELECT CASE WHEN discount > 0 THEN 'With discount' ELSE 'No discount' END AS order_type,
       COUNT(*) AS orders,
       ROUND(AVG(order_value), 0) AS avg_food_value,
       ROUND(AVG(net_amount), 0) AS avg_paid,
       SUM(discount) AS total_discount_given
FROM orders_clean
WHERE order_status = 'Delivered'
GROUP BY order_type;

-- Free-delivery threshold (Rs 499): how many orders just cross it?
SELECT
    CASE WHEN order_value < 400 THEN 'Below 400'
         WHEN order_value < 499 THEN '400-498 (just below)'
         WHEN order_value < 600 THEN '499-599 (just above)'
         ELSE '600+' END AS value_band,
    COUNT(*) AS orders,
    SUM(delivery_fee) AS delivery_fees_collected
FROM orders_clean
WHERE order_status = 'Delivered'
GROUP BY value_band
ORDER BY MIN(order_value);
