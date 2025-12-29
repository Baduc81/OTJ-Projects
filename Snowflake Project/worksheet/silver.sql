-- | Kiểu            | Có timezone? | Bị ảnh hưởng bởi `TIMEZONE` session? |
-- | --------------- | ------------ | ------------------------------------ |
-- | `TIMESTAMP_NTZ` | Không      |  Không                              |
-- | `TIMESTAMP_LTZ` | Có         |  Có                                 |
-- | `TIMESTAMP_TZ`  | CÓ Lưu kèm TZ |                                    |
USE DATABASE ecommerce_dw;
CREATE OR REPLACE SCHEMA silver;
USE SCHEMA silver;

ALTER SESSION SET TIMEZONE = 'Asia/Ho_Chi_Minh';

SELECT CURRENT_TIMESTAMP();
CREATE OR REPLACE TABLE silver.customers (
    customer_id STRING,
    name STRING,
    email STRING,
    created_at TIMESTAMP_LTZ,
    updated_at TIMESTAMP_LTZ
);

CREATE OR REPLACE TASK silver.task_load_customers
WAREHOUSE = compute_wh
WHEN SYSTEM$STREAM_HAS_DATA('bronze.stream_bronze_customers')
AS
MERGE INTO silver.customers tgt
USING (
    SELECT
        customer_id,
        name,
        email,
        created_at,
        METADATA$ACTION,
        CURRENT_TIMESTAMP() AS updated_at
    FROM bronze.stream_bronze_customers
) src
ON tgt.customer_id = src.customer_id

WHEN MATCHED AND src.METADATA$ACTION = 'INSERT' THEN
    UPDATE SET
        tgt.name = src.name,
        tgt.email = src.email,
        tgt.updated_at = src.updated_at

WHEN NOT MATCHED AND src.METADATA$ACTION = 'INSERT' THEN
    INSERT (
        customer_id,
        name,
        email,
        created_at,
        updated_at
    )
    VALUES (
        src.customer_id,
        src.name,
        src.email,
        src.created_at,
        src.updated_at
    );

-- To start the task manually (if not scheduled)
ALTER TASK silver.task_load_customers RESUME;


----------------------------------------------------------------------------
CREATE OR REPLACE TABLE silver.products (
    product_sk NUMBER AUTOINCREMENT,   -- surrogate key
    product_id STRING,                  -- business key
    name STRING,
    category STRING,
    price FLOAT,

    start_date TIMESTAMP_LTZ,
    end_date TIMESTAMP_LTZ,
    is_current BOOLEAN,
    is_deleted BOOLEAN,

    created_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE OR REPLACE PROCEDURE silver.sp_products_scd2()
RETURNS STRING
LANGUAGE SQL
AS
$$
DECLARE v_now TIMESTAMP_LTZ;
BEGIN
    v_now := CURRENT_TIMESTAMP;

    UPDATE silver.products tgt
    SET
        end_date = v_now,
        is_current = FALSE
    FROM temp_products src
    WHERE tgt.product_id = src.product_id
      AND tgt.is_current = TRUE
      AND (
            tgt.name <> src.name OR
            tgt.category <> src.category OR
            tgt.price <> src.price
          );

    INSERT INTO silver.products (
        product_id, name, category, price,
        start_date, end_date, is_current, is_deleted
    )
    SELECT
        src.product_id,
        src.name,
        src.category,
        src.price,
        v_now,
        NULL,
        TRUE,
        FALSE
    FROM temp_products src
    LEFT JOIN silver.products tgt
        ON src.product_id = tgt.product_id
       AND tgt.is_current = TRUE
    WHERE tgt.product_id IS NULL;
END;

$$;

CREATE OR REPLACE TASK silver.products_scd2_task
WAREHOUSE = COMPUTE_WH
WHEN SYSTEM$STREAM_HAS_DATA('bronze.stream_bronze_products')
AS
CALL silver.sp_products_scd2();

ALTER TASK silver.products_scd2_task RESUME;


-- ============================================================================
-- ORDERS TABLE - SCD1 (Type 1)
-- ============================================================================
-- Keep only current order status (no history tracking)
-- Update order record in place when status changes
CREATE OR REPLACE TABLE silver.orders (
    order_id STRING PRIMARY KEY,            -- business key
    customer_id STRING,                     -- foreign key
    
    order_status STRING,                    -- CREATED, PAID, SHIPPED, CANCELED
    
    created_at TIMESTAMP_LTZ,               -- when order was created
    updated_at TIMESTAMP_LTZ                -- when status was last updated
);

CREATE OR REPLACE PROCEDURE silver.sp_orders_scd1()
RETURNS STRING
LANGUAGE SQL
AS
$$
DECLARE
    inserted_count INT;
    updated_count INT;
BEGIN
    -- Merge orders: update status if changed, insert if new
    MERGE INTO silver.orders tgt
    USING (
        SELECT order_id, customer_id, order_status, order_created_at, order_updated_at
        FROM bronze.stream_bronze_orders
    ) src
    ON tgt.order_id = src.order_id
    
    WHEN MATCHED THEN
        UPDATE SET
            tgt.order_status = src.order_status,
            tgt.updated_at = CURRENT_TIMESTAMP
    
    WHEN NOT MATCHED THEN
        INSERT (order_id, customer_id, order_status, created_at, updated_at)
        VALUES (src.order_id, src.customer_id, src.order_status, src.order_created_at, CURRENT_TIMESTAMP);
    
    inserted_count := (SELECT COUNT(*) FROM bronze.stream_bronze_orders WHERE METADATA$ACTION = 'INSERT');
    updated_count := (SELECT COUNT(*) FROM bronze.stream_bronze_orders WHERE METADATA$ACTION = 'UPDATE');
    
    RETURN 'SCD1 orders processed: ' || inserted_count || ' inserts, ' || updated_count || ' updates';
END;
$$;

CREATE OR REPLACE TASK silver.orders_scd1_task
WAREHOUSE = COMPUTE_WH
WHEN SYSTEM$STREAM_HAS_DATA('bronze.stream_bronze_orders')
AS
CALL silver.sp_orders_scd1();

ALTER TASK silver.orders_scd1_task RESUME;

-- ============================================================================
-- ORDER_ITEMS TABLE - UPSERT (Type 1)
-- ============================================================================
-- Keep only current order items (no history tracking)
-- Update quantity/price in place when items are modified
-- Once order is SHIPPED/CANCELED -> items should be locked (business logic)
CREATE OR REPLACE TABLE silver.order_items (
    order_item_id STRING PRIMARY KEY,       -- business key
    order_id STRING,                        -- foreign key to orders
    product_id STRING,                      -- foreign key to products
    quantity INT,                           -- quantity ordered
    item_price FLOAT,                       -- price at purchase time
    
    created_at TIMESTAMP_LTZ,               -- when item was added
    updated_at TIMESTAMP_LTZ                -- when item was last modified
);

CREATE OR REPLACE PROCEDURE silver.sp_order_items_upsert()
RETURNS STRING
LANGUAGE SQL
AS
$$
DECLARE
    inserted_count INT;
    updated_count INT;
BEGIN
    -- Merge order items: update quantity/price if changed, insert if new
    MERGE INTO silver.order_items tgt
    USING (
        SELECT order_item_id, order_id, product_id, quantity, item_price, order_item_created_at, order_item_updated_at
        FROM bronze.stream_bronze_order_items
    ) src
    ON tgt.order_item_id = src.order_item_id
    
    WHEN MATCHED THEN
        UPDATE SET
            tgt.quantity = src.quantity,
            tgt.item_price = src.item_price,
            tgt.updated_at = CURRENT_TIMESTAMP
    
    WHEN NOT MATCHED THEN
        INSERT (order_item_id, order_id, product_id, quantity, item_price, created_at, updated_at)
        VALUES (src.order_item_id, src.order_id, src.product_id, src.quantity, src.item_price, src.order_item_created_at, CURRENT_TIMESTAMP);
    
    inserted_count := (SELECT COUNT(*) FROM bronze.stream_bronze_order_items WHERE METADATA$ACTION = 'INSERT');
    updated_count := (SELECT COUNT(*) FROM bronze.stream_bronze_order_items WHERE METADATA$ACTION = 'UPDATE');
    
    RETURN 'Order items upserted: ' || inserted_count || ' inserts, ' || updated_count || ' updates';
END;
$$;

CREATE OR REPLACE TASK silver.order_items_upsert_task
WAREHOUSE = COMPUTE_WH
WHEN SYSTEM$STREAM_HAS_DATA('bronze.stream_bronze_order_items')
AS
CALL silver.sp_order_items_upsert();

ALTER TASK silver.order_items_upsert_task RESUME;

SHOW TASKS;

-- ============================================================================
-- TEST QUERIES
-- ============================================================================
SHOW TASKS;

SELECT * FROM silver.customers;
SELECT * FROM silver.products;
SELECT * FROM silver.orders;
SELECT * FROM silver.order_items;

SELECT * FROM TABLE(silver.sp_products_scd2());