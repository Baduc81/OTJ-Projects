
USE DATABASE ecommerce_dw;
CREATE OR REPLACE SCHEMA gold;
USE SCHEMA gold;

ALTER SESSION SET TIMEZONE = 'Asia/Ho_Chi_Minh';

-- ============================================================================
-- DIMENSIONS
-- ============================================================================

-- Current customers (from SCD1 MERGE in silver)
CREATE OR REPLACE VIEW gold.dim_customers AS
SELECT
    customer_id,
    name,
    email,
    created_at,
    updated_at
FROM silver.customers;

-- Current products only (exclude deleted)
CREATE OR REPLACE VIEW gold.dim_products_current AS
SELECT
    product_sk,
    product_id,
    name,
    category,
    price,
    start_date,
    created_at
FROM silver.products
WHERE is_current = TRUE
  AND COALESCE(is_deleted, FALSE) = FALSE;

-- Full product history (SCD2)
CREATE OR REPLACE VIEW gold.dim_products_history AS
SELECT
    product_sk,
    product_id,
    name,
    category,
    price,
    start_date,
    end_date,
    is_current,
    is_deleted,
    created_at
FROM silver.products;

-- ============================================================================
-- FACT (single) = Orders joined with Order Items
-- ============================================================================
CREATE OR REPLACE VIEW gold.fact_orders_items AS
SELECT
    oi.order_item_id,
    oi.order_id,
    o.customer_id,
    oi.product_id,
    o.order_status,
    oi.quantity,
    oi.item_price,
    oi.quantity * oi.item_price AS line_amount,
    -- timestamps
    o.created_at  AS order_created_at,
    o.updated_at  AS order_updated_at,
    oi.created_at AS item_created_at,
    oi.updated_at AS item_updated_at
FROM silver.order_items oi
JOIN silver.orders o
  ON oi.order_id = o.order_id;

-- ============================================================================
-- ANALYTICS
-- ============================================================================

-- Sales metrics by customer
CREATE OR REPLACE VIEW gold.sales_by_customer AS
SELECT
    f.customer_id,
    COUNT(DISTINCT f.order_id)                 AS orders,
    SUM(f.quantity)                            AS units,
    SUM(f.line_amount)                         AS revenue,
    MIN(f.order_created_at)                    AS first_order_at,
    MAX(COALESCE(f.order_updated_at, f.order_created_at)) AS last_order_at
FROM gold.fact_orders_items f
GROUP BY f.customer_id
ORDER BY revenue DESC;

-- Product performance (current products only)
CREATE OR REPLACE VIEW gold.sales_by_product AS
SELECT
    dp.product_id,
    dp.name,
    dp.category,
    SUM(f.quantity)     AS units,
    SUM(f.line_amount)  AS revenue,
    COUNT(*)            AS lines
FROM gold.fact_orders_items f
JOIN gold.dim_products_current dp
  ON f.product_id = dp.product_id
GROUP BY dp.product_id, dp.name, dp.category
ORDER BY revenue DESC;

-- ============================================================================
-- TEST QUERIES
-- ============================================================================

-- Quick checks
SELECT * FROM gold.dim_customers LIMIT 20;
SELECT * FROM gold.dim_products_current LIMIT 20;
SELECT * FROM gold.dim_products_history LIMIT 20;
SELECT * FROM gold.fact_orders_items LIMIT 20;
SELECT * FROM gold.sales_by_customer LIMIT 20;
SELECT * FROM gold.sales_by_product LIMIT 20;
