CREATE OR REPLACE DATABASE TEST_DB;
USE DATABASE TEST_DB;

CREATE OR REPLACE SCHEMA silver;
CREATE OR REPLACE SCHEMA bronze;
USE SCHEMA bronze;

-- truncate table bronze.customers;
-- truncate table bronze.duplicates_audit;
-- truncate table silver.customers;

CREATE OR REPLACE TABLE bronze.customers (
    customer_id STRING,                 -- Unique customer identifier
    name STRING,                        -- Customer full name
    email STRING,                       -- Customer email address
    created_at TIMESTAMP_LTZ,           -- Record creation timestamp
    ingest_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP  -- Ingestion timestamp
);

CREATE OR REPLACE STREAM bronze.customers_stream
  ON TABLE bronze.customers;

-- Insert first batch of customers
INSERT INTO bronze.customers (customer_id, name, email, created_at) VALUES
('1', 'Alice Smith', 'alice.smith@example.com', CURRENT_TIMESTAMP),
('1', 'Batman Smith', 'batman.smith@example.com', DATEADD(DAY, -20, CURRENT_TIMESTAMP)), -- 20 days before
('2', 'Bob Johnson', 'bob.johnson@example.com', CURRENT_TIMESTAMP),
('2', 'Bob Johnson', 'bob.johnson@example.com', CURRENT_TIMESTAMP),
('2', 'Bob Johnson', 'bob.johnson@example.com', CURRENT_TIMESTAMP),
('3', 'Charlie Brown', 'charlie.brown@example.com', DATEADD(DAY, -1, CURRENT_TIMESTAMP)), -- a day before
('3', 'Charlie Red', 'charlie.brown@example.com', CURRENT_TIMESTAMP),
('4', 'Diana Prince', 'diana.prince@example.com', CURRENT_TIMESTAMP);
SELECT * FROM bronze.customers;
INSERT INTO bronze.customers (customer_id, name, email, created_at) VALUES
('1', 'Alice Baron', 'alice.smith@example.com', DATEADD(DAY, 1, CURRENT_TIMESTAMP)); -- a day later
SELECT * FROM bronze.customers_stream;

CREATE OR REPLACE TEMP TABLE customer_stream_table AS
SELECT * FROM bronze.customers_stream;
select * from customer_stream_table;
-- DELETE FROM bronze.customers WHERE NAME = 'Alice Baron';
-- DROP STREAM IF EXISTS bronze.customers_stream;

CREATE OR REPLACE TABLE silver.customers (
    customer_id STRING,
    name STRING,
    email STRING,
    ingest_at TIMESTAMP_LTZ,
    start_date TIMESTAMP_LTZ,
    end_date TIMESTAMP_LTZ,
    is_current BOOLEAN
);

--- Mô phỏng bản ghi hiện tại trong bảng silver.customers, dòng thời gian bắt đầu từ 10 ngày trước
INSERT INTO silver.customers (customer_id, name, email, ingest_at, start_date, end_date, is_current) VALUES
('1', 'Alice Smith', 'alice.smith@example.com', DATEADD(DAY, -10, CURRENT_TIMESTAMP),DATEADD(DAY, -10, CURRENT_TIMESTAMP), NULL, TRUE);

SELECT * FROM silver.customers;

CREATE OR REPLACE TABLE bronze.duplicates_audit (
    customer_id STRING,
    name STRING,
    email STRING,
    created_at TIMESTAMP_LTZ,
    ingest_at TIMESTAMP_LTZ,
    place STRING,
    audit_timestamp TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP
);

--- Detect duplicates in the raw stream and log them into the audit table
INSERT INTO bronze.duplicates_audit (customer_id, name, email, created_at, ingest_at, place)
WITH raw_ranked AS (
    SELECT 
        customer_id,
        name,
        email,
        created_at,
        ingest_at,
        ROW_NUMBER() OVER (PARTITION BY customer_id, name, email ORDER BY created_at, customer_id DESC) AS dup_rn
    FROM bronze.customer_stream_table
)
SELECT 
    customer_id,
    name,
    email,
    created_at,
    ingest_at,
    CONCAT('raw_stream - ', dup_rn) AS place
FROM raw_ranked
WHERE dup_rn > 1;

SELECT * FROM bronze.duplicates_audit;

CREATE OR REPLACE TEMP TABLE raw_distinct AS
WITH raw_ranked AS (
    SELECT 
        customer_id,
        name,
        email,
        created_at,
        ingest_at,
        ROW_NUMBER() OVER (PARTITION BY customer_id, name, email, created_at ORDER BY created_at, customer_id DESC) AS dup_rn
    FROM bronze.customer_stream_table
)
SELECT 
    customer_id,
    name,
    email,
    created_at,
    ingest_at
FROM raw_ranked
WHERE dup_rn = 1;

SELECT * FROM raw_distinct;

------------------------------------------------
-- Dectect actual changes. I mean, each attribute changes
-- But in this case, We already have distinct records in raw_distinct table, so no need to deduplicate again
------------------------------------------------
-- CREATE OR REPLACE TEMP TABLE change_events AS
-- SELECT 
--     customer_id,
--     name,
--     email,
--     created_at as start_date,
--     LAG(name) OVER (PARTITION BY customer_id ORDER BY created_at) AS prev_name,
--     LAG(email) OVER (PARTITION BY customer_id ORDER BY created_at) AS prev_email,
--     LAG(created_at) OVER (PARTITION BY customer_id ORDER BY created_at) AS prev_created_at
-- FROM raw_distinct
-- QUALIFY 
--     prev_name IS NULL OR name != prev_name OR
--     prev_email IS NULL OR email != prev_email OR
--     prev_created_at IS NULL OR created_at != prev_created_at;

-- SELECT * FROM change_events;

-- CREATE OR REPLACE TEMP TABLE change_segments AS
-- SELECT
--     customer_id,
--     name,
--     email,
--     start_date,
--     LEAD(start_date) OVER (PARTITION BY customer_id ORDER BY start_date) AS end_date
-- FROM change_events;

CREATE OR REPLACE TEMP TABLE change_segments AS
SELECT
    customer_id,
    name,
    email,
    created_at as start_date,
    LEAD(created_at) OVER (PARTITION BY customer_id ORDER BY created_at) AS end_date
FROM raw_distinct;

SELECT * FROM change_segments;
----
---- Những bản ghi thay đổi thành công, làm tgt.is_current = FALSE
UPDATE silver.customers tgt
SET
    end_date = cs.start_date,
    is_current = FALSE
FROM (
    SELECT *
    FROM change_segments
    WHERE end_date IS NULL
) cs
WHERE tgt.customer_id = cs.customer_id
    AND tgt.is_current = TRUE
    AND (
            tgt.name <> cs.name OR
            tgt.email <> cs.email
        )
    AND tgt.start_date < cs.start_date;

select * from silver.customers;
----
---- Những bản ghi không thể làm tgt.is_current = FALSE (vì không cập nhật thông tin mới)
INSERT INTO bronze.duplicates_audit (customer_id, name, email, created_at, ingest_at, place)
SELECT
    customer_id,
    name,
    email,
    start_date as created_at,
    NULL,
    'NO UPDATE' AS place
FROM (
    SELECT cs.*
    FROM change_segments cs
    JOIN silver.customers tgt
    ON cs.customer_id = tgt.customer_id
    WHERE tgt.is_current = TRUE
    AND tgt.name = cs.name 
    AND tgt.email = cs.email
);

SELECT * FROM bronze.duplicates_audit;
--- Những bản ghi có thông tin thay đổi nhưng created_at lại nhỏ hơn bản ghi hiện tại thì end_date của bản ghi mới sẽ là start_date của bản ghi hiện tại
UPDATE change_segments cs
SET end_date = tgt.start_date
FROM silver.customers tgt
WHERE cs.customer_id = tgt.customer_id
    AND tgt.is_current = TRUE
    AND (
            tgt.name <> cs.name OR
            tgt.email <> cs.email
        )
    AND cs.start_date < tgt.start_date;

SELECT * FROM change_segments;

--- Cập nhật những bản ghi mới / thay đổi
INSERT INTO silver.customers (customer_id, name, email, ingest_at, start_date, end_date, is_current)
SELECT
    cs.customer_id,
    cs.name,
    cs.email,
    CURRENT_TIMESTAMP,
    cs.start_date,
    cs.end_date,
    CASE WHEN cs.end_date IS NULL THEN TRUE ELSE FALSE END AS is_current
FROM change_segments cs
LEFT JOIN silver.customers tgt
    ON cs.customer_id = tgt.customer_id
    AND tgt.is_current = TRUE
WHERE (tgt.customer_id IS NULL)
   OR (tgt.name <> cs.name OR tgt.email <> cs.email); -- hoặc các bản ghi có nội dung khác bản ghi hiện tại nhưng created_at lại nhỏ hơn bản ghi hiện tại đã được xử lý ở bước UPDATE trước đó

SELECT * FROM silver.customers;
SELECT * FROM bronze.duplicates_audit;