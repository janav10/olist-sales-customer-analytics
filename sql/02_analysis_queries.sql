-- 02_analysis_queries.sql
-- Each query starts with "-- name: <name>"; src/run_pipeline.py runs them all
-- and saves each result to outputs/<name>.csv. Analysis uses delivered orders
-- unless stated otherwise.

-- name: kpis
SELECT
    COUNT(*)                                             AS delivered_orders,
    (SELECT COUNT(*) FROM fact_orders)                   AS all_orders,
    ROUND(SUM(payment_value), 2)                         AS revenue,
    ROUND(AVG(payment_value), 2)                         AS average_order_value,
    ROUND(AVG(delivery_days), 1)                         AS avg_delivery_days,
    ROUND(AVG(CASE WHEN is_late THEN 1.0 ELSE 0 END), 4) AS late_rate,
    ROUND(AVG(review_score), 2)                          AS avg_review_score
FROM fact_orders
WHERE order_status = 'delivered';

-- name: review_by_delivery
-- The headline finding: how much does a late delivery hurt the review?
SELECT
    CASE WHEN is_late THEN 'Late' ELSE 'On time' END     AS delivery,
    COUNT(*)                                             AS orders,
    ROUND(AVG(review_score), 2)                          AS avg_review_score,
    ROUND(AVG(CASE WHEN review_score <= 2 THEN 1.0 ELSE 0 END), 3) AS share_1_2_star,
    ROUND(AVG(CASE WHEN review_score = 5 THEN 1.0 ELSE 0 END), 3)  AS share_5_star
FROM fact_orders
WHERE order_status = 'delivered' AND is_late IS NOT NULL AND review_score IS NOT NULL
GROUP BY 1
ORDER BY 1 DESC;

-- name: review_by_days_late
SELECT
    CASE
        WHEN days_vs_estimate <= -7 THEN '1: 7+ days early'
        WHEN days_vs_estimate <= 0  THEN '2: 0-6 days early'
        WHEN days_vs_estimate <= 3  THEN '3: 1-3 days late'
        WHEN days_vs_estimate <= 7  THEN '4: 4-7 days late'
        ELSE                             '5: 8+ days late'
    END                                   AS bucket,
    COUNT(*)                              AS orders,
    ROUND(AVG(review_score), 2)           AS avg_review_score
FROM fact_orders
WHERE order_status = 'delivered' AND days_vs_estimate IS NOT NULL AND review_score IS NOT NULL
GROUP BY 1 ORDER BY 1;

-- name: late_by_customer_state
SELECT
    c.customer_state                                       AS state,
    COUNT(*)                                               AS orders,
    SUM(CASE WHEN o.is_late THEN 1 ELSE 0 END)             AS late_orders,
    ROUND(AVG(CASE WHEN o.is_late THEN 1.0 ELSE 0 END), 3) AS late_rate,
    ROUND(AVG(o.delivery_days), 1)                         AS avg_delivery_days,
    ROUND(AVG(o.review_score), 2)                          AS avg_review_score
FROM fact_orders o
JOIN dim_customer c USING (customer_id)
WHERE o.order_status = 'delivered' AND o.is_late IS NOT NULL
GROUP BY 1
ORDER BY late_orders DESC;

-- name: late_by_category
SELECT
    p.category,
    COUNT(DISTINCT f.order_id)                                       AS orders,
    COUNT(DISTINCT CASE WHEN f.is_late THEN f.order_id END)          AS late_orders,
    ROUND(COUNT(DISTINCT CASE WHEN f.is_late THEN f.order_id END)
          / COUNT(DISTINCT f.order_id), 3)                           AS late_rate,
    ROUND(SUM(f.price), 0)                                           AS revenue
FROM fact_order_items f
JOIN dim_product p USING (product_id)
WHERE f.order_status = 'delivered' AND f.is_late IS NOT NULL
GROUP BY 1
HAVING COUNT(DISTINCT f.order_id) >= 500
ORDER BY late_orders DESC;

-- name: late_by_seller_state
SELECT
    s.seller_state,
    COUNT(DISTINCT f.order_id)                                       AS orders,
    ROUND(COUNT(DISTINCT CASE WHEN f.is_late THEN f.order_id END)
          / COUNT(DISTINCT f.order_id), 3)                           AS late_rate
FROM fact_order_items f
JOIN dim_seller s USING (seller_id)
WHERE f.order_status = 'delivered' AND f.is_late IS NOT NULL
GROUP BY 1
HAVING COUNT(DISTINCT f.order_id) >= 300
ORDER BY late_rate DESC;

-- name: monthly_trend
SELECT
    strftime(purchase_date, '%Y-%m')                         AS month,
    COUNT(*)                                                 AS orders,
    ROUND(SUM(payment_value), 0)                             AS revenue,
    ROUND(AVG(payment_value), 2)                             AS average_order_value,
    ROUND(AVG(CASE WHEN is_late THEN 1.0 ELSE 0 END), 3)     AS late_rate,
    ROUND(AVG(review_score), 2)                              AS avg_review_score
FROM fact_orders
WHERE order_status = 'delivered'
  AND purchase_date BETWEEN DATE '2017-01-01' AND DATE '2018-08-31'   -- complete months only
GROUP BY 1
ORDER BY 1;

-- name: revenue_by_category
SELECT
    p.category,
    COUNT(DISTINCT f.order_id)          AS orders,
    ROUND(SUM(f.price), 0)              AS revenue,
    ROUND(AVG(f.price), 2)              AS avg_item_price,
    ROUND(AVG(f.review_score), 2)       AS avg_review_score
FROM fact_order_items f
JOIN dim_product p USING (product_id)
WHERE f.order_status = 'delivered'
GROUP BY 1
ORDER BY revenue DESC
LIMIT 15;

-- name: customer_retention
-- customer_unique_id identifies a person across orders (customer_id is per order).
WITH per_customer AS (
    SELECT c.customer_unique_id, COUNT(*) AS orders, SUM(o.payment_value) AS spend
    FROM fact_orders o JOIN dim_customer c USING (customer_id)
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    COUNT(*)                                                AS customers,
    SUM(CASE WHEN orders > 1 THEN 1 ELSE 0 END)             AS repeat_customers,
    ROUND(AVG(CASE WHEN orders > 1 THEN 1.0 ELSE 0 END), 4) AS repeat_rate,
    ROUND(AVG(spend), 2)                                    AS avg_spend_per_customer,
    ROUND(AVG(CASE WHEN orders > 1 THEN spend END), 2)      AS avg_spend_repeat_customers
FROM per_customer;

-- name: retention_by_first_review
-- Do customers whose first order went badly come back less often?
WITH ranked AS (
    SELECT c.customer_unique_id, o.review_score, o.is_late,
           ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp) AS n,
           COUNT(*)     OVER (PARTITION BY c.customer_unique_id) AS total_orders
    FROM fact_orders o JOIN dim_customer c USING (customer_id)
    WHERE o.order_status = 'delivered'
)
SELECT
    CASE WHEN is_late THEN 'First order late' ELSE 'First order on time' END AS first_order,
    COUNT(*)                                                 AS customers,
    ROUND(AVG(CASE WHEN total_orders > 1 THEN 1.0 ELSE 0 END), 4) AS repeat_rate
FROM ranked
WHERE n = 1 AND is_late IS NOT NULL
GROUP BY 1;

-- name: payment_mix
SELECT
    main_payment_type,
    COUNT(*)                         AS orders,
    ROUND(SUM(payment_value), 0)     AS revenue,
    ROUND(AVG(payment_value), 2)     AS average_order_value,
    ROUND(AVG(installments), 1)      AS avg_installments
FROM fact_orders
WHERE order_status = 'delivered'
GROUP BY 1
ORDER BY revenue DESC;
