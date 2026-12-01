-- 01_star_schema.sql
-- Builds a star schema from the 9 raw Olist tables (DuckDB dialect).
-- {data_dir} is replaced by src/run_pipeline.py with the path to data/raw.

-- ---------- Staging: raw CSVs ----------
CREATE OR REPLACE TABLE stg_orders      AS SELECT * FROM read_csv_auto('{data_dir}/olist_orders_dataset.csv.gz');
CREATE OR REPLACE TABLE stg_items       AS SELECT * FROM read_csv_auto('{data_dir}/olist_order_items_dataset.csv.gz');
CREATE OR REPLACE TABLE stg_payments    AS SELECT * FROM read_csv_auto('{data_dir}/olist_order_payments_dataset.csv.gz');
CREATE OR REPLACE TABLE stg_reviews     AS SELECT * FROM read_csv_auto('{data_dir}/olist_order_reviews_dataset.csv.gz');
CREATE OR REPLACE TABLE stg_customers   AS SELECT * FROM read_csv_auto('{data_dir}/olist_customers_dataset.csv.gz', types={'customer_zip_code_prefix': 'VARCHAR'});
CREATE OR REPLACE TABLE stg_sellers     AS SELECT * FROM read_csv_auto('{data_dir}/olist_sellers_dataset.csv.gz', types={'seller_zip_code_prefix': 'VARCHAR'});
CREATE OR REPLACE TABLE stg_products    AS SELECT * FROM read_csv_auto('{data_dir}/olist_products_dataset.csv.gz');
CREATE OR REPLACE TABLE stg_categories  AS SELECT * FROM read_csv_auto('{data_dir}/product_category_name_translation.csv.gz');

-- ---------- Dimensions ----------
CREATE OR REPLACE TABLE dim_customer AS
SELECT
    customer_id,
    customer_unique_id,                -- the real person; customer_id is per order
    customer_city,
    customer_state
FROM stg_customers;

CREATE OR REPLACE TABLE dim_seller AS
SELECT seller_id, seller_city, seller_state FROM stg_sellers;

CREATE OR REPLACE TABLE dim_product AS
SELECT
    p.product_id,
    CASE p.product_category_name   -- two categories missing from Olist's translation file
        WHEN 'pc_gamer' THEN 'pc_gamer'
        WHEN 'portateis_cozinha_e_preparadores_de_alimentos' THEN 'kitchen_portables_food_prep'
        ELSE COALESCE(t.product_category_name_english, 'unknown')
    END AS category,
    p.product_weight_g,
    p.product_photos_qty
FROM stg_products p
LEFT JOIN stg_categories t USING (product_category_name);

CREATE OR REPLACE TABLE dim_date AS
SELECT
    d::DATE                          AS date,
    year(d)                          AS year,
    month(d)                         AS month_number,
    strftime(d, '%Y-%m')             AS year_month,
    'Q' || quarter(d) || ' ' || year(d) AS year_quarter,
    dayname(d)                       AS weekday
FROM range(DATE '2016-09-01', DATE '2018-12-31', INTERVAL 1 DAY) t(d);

-- ---------- Facts ----------
-- One row per order: status, delivery performance, payment and review.
CREATE OR REPLACE TABLE fact_orders AS
WITH pay AS (
    SELECT order_id,
           SUM(payment_value)          AS payment_value,
           MAX(payment_installments)   AS installments,
           arg_max(payment_type, payment_value) AS main_payment_type
    FROM stg_payments GROUP BY order_id
),
rev AS (   -- a few orders have several reviews: keep the latest
    SELECT order_id, arg_max(review_score, review_answer_timestamp) AS review_score
    FROM stg_reviews GROUP BY order_id
),
items AS (
    SELECT order_id, COUNT(*) AS items, SUM(price) AS product_value, SUM(freight_value) AS freight_value
    FROM stg_items GROUP BY order_id
)
SELECT
    o.order_id,
    o.customer_id,
    o.order_status,
    o.order_purchase_timestamp::DATE                    AS purchase_date,
    o.order_purchase_timestamp,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    i.items,
    i.product_value,
    i.freight_value,
    p.payment_value,
    p.installments,
    p.main_payment_type,
    r.review_score,
    date_diff('day', o.order_purchase_timestamp, o.order_delivered_customer_date) AS delivery_days,
    date_diff('day', o.order_estimated_delivery_date::DATE, o.order_delivered_customer_date::DATE) AS days_vs_estimate,
    CASE
        WHEN o.order_delivered_customer_date IS NULL THEN NULL
        WHEN o.order_delivered_customer_date::DATE > o.order_estimated_delivery_date::DATE THEN TRUE
        ELSE FALSE
    END                                                  AS is_late
FROM stg_orders o
LEFT JOIN items i USING (order_id)
LEFT JOIN pay   p USING (order_id)
LEFT JOIN rev   r USING (order_id);

-- One row per order item (product + seller grain) for category and seller analysis.
CREATE OR REPLACE TABLE fact_order_items AS
SELECT
    it.order_id,
    it.order_item_id,
    it.product_id,
    it.seller_id,
    fo.customer_id,
    fo.purchase_date,
    it.price,
    it.freight_value,
    fo.is_late,
    fo.review_score,
    fo.order_status
FROM stg_items it
JOIN fact_orders fo USING (order_id);
