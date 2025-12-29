CREATE STORAGE INTEGRATION s3_integration
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = 'S3'
  STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::874831691917:role/lab_role'
  ENABLED = TRUE
  STORAGE_ALLOWED_LOCATIONS = ('s3://s3explore-luminous/');

-- Verify the integration was created successfully
DESCRIBE INTEGRATION s3_integration;
CREATE OR REPLACE DATABASE TEST_DB;
USE DATABASE TEST_DB;

CREATE OR REPLACE SCHEMA bronze;
USE SCHEMA bronze;
CREATE OR REPLACE STAGE bronze_s3_stage
  URL = 's3://s3explore-luminous/ecommerce-data/'
  STORAGE_INTEGRATION = s3_integration;

-- List files available in the S3 stage
ls @bronze_s3_stage/customers/;

CREATE OR REPLACE TABLE bronze.customers (
    customer_id STRING,                 -- Unique customer identifier
    name STRING,                        -- Customer full name
    email STRING,                       -- Customer email address
    created_at TIMESTAMP_LTZ,           -- Record creation timestamp
    ingest_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP  -- Ingestion timestamp
);

CREATE OR REPLACE STREAM bronze.customers_stream
  ON TABLE bronze.customers;

CREATE OR REPLACE FILE FORMAT csv_ff
TYPE = 'CSV'
FIELD_DELIMITER = ','
SKIP_HEADER = 1
NULL_IF = ('NULL', 'null')
FIELD_OPTIONALLY_ENCLOSED_BY = '"';


CREATE OR REPLACE TASK bronze.task_load_customers
  WAREHOUSE = compute_wh
  SCHEDULE = '1 HOUR'                  
  COMMENT = 'Load new customer files from S3 into bronze.customers'
AS
  COPY INTO bronze.customers (
    customer_id,
    name,
    email,
    created_at
  )
  FROM @bronze.bronze_s3_stage/customers/
  FILE_FORMAT = (FORMAT_NAME = bronze.csv_ff)
  ON_ERROR = SKIP_FILE;
--   FORCE = TRUE    
--   MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE; 


ALTER TASK bronze.task_load_customers RESUME;
EXECUTE TASK bronze.task_load_customers;

SELECT * FROM bronze.customers;

DELETE FROM bronze.customers WHERE CUSTOMER_ID = '5';
SELECT * FROM bronze.customers_stream;

INSERT INTO bronze.customers (customer_id, name, email, created_at)
VALUES ('5', 'Alice Johnson', 'ASC@example.com', CURRENT_TIMESTAMP());

truncate table bronze.customers;

------------------------------------------------
truncate table bronze.customers;
drop stream bronze.customers_stream;

SELECT *
FROM TABLE(
  INFORMATION_SCHEMA.COPY_HISTORY(
    TABLE_NAME => 'BRONZE.CUSTOMERS',
    START_TIME => DATEADD('HOUR', -24, CURRENT_TIMESTAMP())
  )
);

------------------------------------------------
CREATE OR REPLACE SCHEMA silver;
USE SCHEMA silver;

CREATE OR REPLACE TABLE silver.customers (
    customer_id STRING,
    name STRING,
    email STRING,
    created_at TIMESTAMP_LTZ,
    start_date TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP,
    end_date TIMESTAMP_LTZ,
    is_current BOOLEAN
);

CREATE OR REPLACE TASK silver.task_load_customers
WAREHOUSE = compute_wh
WHEN SYSTEM$STREAM_HAS_DATA('bronze.customers_stream')
AS
MERGE INTO silver.customers tgt
USING (
    -- Phần 1: Rows để expire (chỉ cho changes, duplicate row với hash cũ để match ON)
    SELECT 
        src.customer_id,
        src.name,        
        src.email,
        src.created_at,
        HASH(cur.customer_id, cur.name, cur.email) AS hash_value  -- hash của dữ liệu CŨ từ current record, để match ON
    FROM bronze.customers_stream src
    INNER JOIN silver.customers cur 
        ON src.customer_id = cur.customer_id 
       AND cur.is_current = TRUE
    WHERE HASH(cur.name, cur.email) <> HASH(src.name, src.email)  -- chỉ lấy khi có thay đổi (detect change)

    UNION ALL

    -- Phần 2: Rows để insert (cho new + changes, với hash_value NULL để không match ON → insert)
    SELECT 
        src.customer_id,
        src.name,
        src.email,
        src.created_at,
        NULL AS hash_value
    FROM bronze.customers_stream src
    LEFT JOIN silver.customers cur 
        ON src.customer_id = cur.customer_id 
       AND cur.is_current = TRUE
    WHERE cur.customer_id IS NULL  -- new records
       OR HASH(cur.name, cur.email) <> HASH(src.name, src.email)  -- changed records (để duplicate với phần 1)
) src
ON tgt.customer_id = src.customer_id 
   AND tgt.is_current = TRUE 
   AND src.hash_value = HASH(tgt.customer_id, tgt.name, tgt.email)  -- match chỉ cho phần 1 (hash cũ == hash tgt cũ) → expire

WHEN MATCHED 
    -- Không cần check lại thay đổi vì đã filter ở USING
THEN UPDATE SET
    tgt.end_date = CURRENT_TIMESTAMP(),
    tgt.is_current = FALSE

WHEN NOT MATCHED THEN INSERT (
    customer_id, name, email, created_at, start_date, end_date, is_current
)
VALUES (
    src.customer_id, src.name, src.email, src.created_at,
    CURRENT_TIMESTAMP(), NULL, TRUE
);

-- To start the task manually (if not scheduled)
ALTER TASK silver.task_load_customers SUSPEND;


SELECT * FROM silver.customers;
TRUNCATE TABLE silver.customers;