-- ============================================================================
-- SNOWFLAKE BRONZE LAYER - E-Commerce Data Warehouse
-- ============================================================================
-- Purpose: Load raw e-commerce data from S3 into Snowflake bronze tables
-- Layer Type: Bronze (Raw Data Layer)
-- ============================================================================
-- ALTER SESSION SET TIMEZONE = 'Asia/Ho_Chi_Minh';
ALTER USER BADUC81 SET TIMEZONE = 'Asia/Ho_Chi_Minh';
SELECT CURRENT_TIMESTAMP;
-- SELECT CURRENT_USER();

-- ============================================================================
-- 1. DATABASE & SCHEMA SETUP
-- ============================================================================
-- Create or replace the main data warehouse database
CREATE OR REPLACE DATABASE ecommerce_dw;

-- Set context to ecommerce_dw database
USE DATABASE ecommerce_dw;

-- Create bronze schema for raw/landing data
CREATE SCHEMA IF NOT EXISTS bronze;
USE SCHEMA bronze;

-- ============================================================================
-- 2. S3 STORAGE INTEGRATION
-- ============================================================================

-- Drop existing S3 integration (if any) to create fresh
DROP STORAGE INTEGRATION s3_integration;

-- Create S3 storage integration for Snowflake to access S3 bucket
-- This allows secure access to S3 without storing credentials
CREATE STORAGE INTEGRATION s3_integration
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = 'S3'
  STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::874831691917:role/lab_role'
  ENABLED = TRUE
  STORAGE_ALLOWED_LOCATIONS = ('s3://s3explore-luminous/');

-- Verify the integration was created successfully
DESCRIBE INTEGRATION s3_integration;

-- Create external stage pointing to S3 bucket location
CREATE OR REPLACE STAGE bronze_s3_stage
  URL = 's3://s3explore-luminous/ecommerce-data/'
  STORAGE_INTEGRATION = s3_integration;

-- List files available in the S3 stage
ls @bronze_s3_stage;


-- ============================================================================
-- 3. BRONZE TABLE DEFINITIONS
-- ============================================================================

-- CUSTOMERS TABLE: Stores customer master data
CREATE OR REPLACE TABLE bronze.customers (
    customer_id STRING,                 -- Unique customer identifier
    name STRING,                        -- Customer full name
    email STRING,                       -- Customer email address
    created_at TIMESTAMP_LTZ            -- Record creation timestamp
);

-- PRODUCTS TABLE: Stores product catalog data
CREATE OR REPLACE TABLE bronze.products (
    product_id STRING,                  -- Unique product identifier
    name STRING,                        -- Product name
    category STRING,                    -- Product category (Electronics, Accessories, etc.)
    price FLOAT                         -- Product price in USD
);

-- ORDERS TABLE: Stores order transaction data
CREATE OR REPLACE TABLE bronze.orders (
    order_id STRING,                    -- Unique order identifier
    customer_id STRING,                 -- Foreign key to customers table
    order_status STRING,                -- Order status (CREATED, PAID, SHIPPED, CANCELED)
    order_created_at TIMESTAMP_LTZ,         -- Order creation timestamp
    order_updated_at TIMESTAMP_LTZ          -- Order last update timestamp
);

-- ORDER_ITEMS TABLE: Stores line items for each order
CREATE OR REPLACE TABLE bronze.order_items (
    order_item_id STRING,               -- Unique order item identifier
    order_id STRING,                    -- Foreign key to orders table
    product_id STRING,                  -- Foreign key to products table
    quantity INT,                       -- Item quantity ordered
    item_price FLOAT,                   -- Item price at time of purchase
    order_item_created_at TIMESTAMP_LTZ,    -- When item was added
    order_item_updated_at TIMESTAMP_LTZ     -- When item was last modified
);


-- ============================================================================
-- 4. FILE FORMAT DEFINITION
-- ============================================================================

-- Define CSV file format for S3 data ingestion
-- Format: CSV with comma delimiter, skip header row, handle NULL values
CREATE OR REPLACE FILE FORMAT csv_ff
TYPE = 'CSV'
FIELD_DELIMITER = ','
SKIP_HEADER = 1
NULL_IF = ('NULL', 'null')
FIELD_OPTIONALLY_ENCLOSED_BY = '"';

-- ============================================================================
-- 5. STREAM DEFINITIONS FOR CHANGE DATA CAPTURE (CDC)
-- ============================================================================
CREATE OR REPLACE STREAM stream_bronze_orders
ON TABLE bronze.orders; 

CREATE OR REPLACE STREAM stream_bronze_order_items
ON TABLE bronze.order_items;

CREATE OR REPLACE STREAM stream_bronze_customers
ON TABLE bronze.customers;

CREATE OR REPLACE STREAM stream_bronze_products
ON TABLE bronze.products;

SELECT * FROM stream_bronze_customers;

SHOW STREAMS;
-- ============================================================================
-- 6. DATA LOADING - COPY INTO BRONZE TABLES
-- ============================================================================

CREATE OR REPLACE PIPE bronze.orders_pipe
  AUTO_INGEST = TRUE
  AS
  COPY INTO bronze.orders
  FROM @bronze_s3_stage/orders/
  FILE_FORMAT = (FORMAT_NAME = csv_ff)
  ON_ERROR = SKIP_FILE;
CREATE OR REPLACE PIPE bronze.order_items_pipe
  AUTO_INGEST = TRUE
  AS
  COPY INTO bronze.order_items
  FROM @bronze_s3_stage/order_items/
  FILE_FORMAT = (FORMAT_NAME = csv_ff)
  ON_ERROR = SKIP_FILE;

CREATE OR REPLACE PIPE bronze.customers_pipe
  AUTO_INGEST = TRUE
  AS
  COPY INTO bronze.customers
  FROM @bronze_s3_stage/customers/
  FILE_FORMAT = (FORMAT_NAME = csv_ff)
  ON_ERROR = SKIP_FILE;

CREATE OR REPLACE PIPE bronze.products_pipe
  AUTO_INGEST = TRUE
  AS
  COPY INTO bronze.products
  FROM @bronze_s3_stage/products/
  FILE_FORMAT = (FORMAT_NAME = csv_ff)
  ON_ERROR = SKIP_FILE;

SHOW PIPES;

SELECT SYSTEM$PIPE_STATUS('bronze.customers_pipe');
SELECT SYSTEM$PIPE_STATUS('bronze.products_pipe');
SELECT SYSTEM$PIPE_STATUS('bronze.orders_pipe');

SELECT SYSTEM$PIPE_STATUS('bronze.order_items_pipe');

SELECT * FROM bronze.customers;
SELECT * FROM bronze.products;
SELECT * FROM bronze.orders; 
SELECT * FROM bronze.order_items;

-- ============================================================================

SELECT * FROM bronze.stream_bronze_customers;

SELECT * FROM bronze.stream_bronze_products;

SELECT * FROM TABLE();

USE DATABASE ecommerce_dw;
USE SCHEMA bronze;

SELECT CURRENT_TIMESTAMP();