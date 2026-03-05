WITH 
--renamed and cast columns to right data types
columns_renamed_and_cast AS(
  SELECT 
    invoice_and_item_number AS invoice_item_id
    , date AS order_date
    , CAST(store_number AS INTEGER) AS store_id
    , store_name
    , address
    , city
    , CAST(REPLACE(REPLACE(zip_code,'.0',''), '712-2', '51529') AS INTEGER)  AS zip_code
    , store_location
    , CAST(county_number AS INTEGER) AS county_id
    , county
    , CAST(REPLACE(category, '.0', '') AS INTEGER) AS product_category_id
    , category_name AS product_category
    , CAST(REPLACE(vendor_number, '.0', '') AS INTEGER) AS brand_id
    , vendor_name AS brand_name
    , CAST(REPLACE(item_number, '.0', '') AS INTEGER) AS product_id
    , item_description AS product_name
    , pack
    , bottle_volume_ml
    , CAST(state_bottle_cost AS NUMERIC)
    , CAST(state_bottle_retail AS NUMERIC) AS product_retail_price
    , bottles_sold AS product_sales_amount
    , CAST(sale_dollars AS NUMERIC) AS product_revenue
    , CAST(volume_sold_liters AS NUMERIC) AS product_volume_sold
    , CAST(volume_sold_gallons AS NUMERIC)
  FROM `vit-lam-data.public_data_sample.iowa_liquor_sales`
)
--select columns useful for data analysis
, selected_columns AS(
  SELECT 
    invoice_item_id
    , order_date
    , store_id 
    , store_name
    , city
    , county_id 
    , county
    , product_category_id
    , product_category 
    , brand_id
    , brand_name 
    , product_id 
    , product_name
    , product_retail_price 
    , product_sales_amount 
    , product_revenue 
    , product_volume_sold
  FROM columns_renamed_and_cast
)
--ranking deduplicated data via their order date in a descending order, as brands, products... could be renamed ==> we have to take their latest name as reference
, deduplication_ranking AS(
  SELECT
    *
    , ROW_NUMBER() OVER(
      PARTITION BY selected_columns.store_id
      ORDER BY order_date DESC
    ) AS store_dedup_rank
    , ROW_NUMBER() OVER(
      PARTITION BY selected_columns.product_category_id
      ORDER BY order_date DESC
    ) AS category_dedup_rank
    , ROW_NUMBER() OVER(
      PARTITION BY selected_columns.brand_id
      ORDER BY order_date DESC
    ) AS brand_dedup_rank
    , ROW_NUMBER() OVER(
      PARTITION BY selected_columns.product_id
      ORDER BY order_date DESC
    ) AS product_dedup_rank
  FROM selected_columns
)
--the following 4 CTE are tables for deduplication purpose and later would be joined with the main CTE
, store AS(
  SELECT 
    store_id
    , store_name
  FROM deduplication_ranking
  WHERE store_dedup_rank = 1
)
, category AS(
  SELECT 
    product_category_id
    , product_category
  FROM deduplication_ranking
  WHERE category_dedup_rank = 1
)
, brand AS(
  SELECT 
    brand_id 
    , brand_name
  FROM deduplication_ranking
  WHERE brand_dedup_rank = 1
)
, product AS(
  SELECT 
    product_id
    , product_name
  FROM deduplication_ranking
  WHERE product_dedup_rank = 1
)
--join the previous tables with columns selected
, deduplicated_data AS(
  SELECT 
    invoice_item_id
    , order_date
    , store.store_id 
    , store.store_name 
    , city
    , county_id 
    , county
    , category.product_category_id
    , category.product_category 
    , brand.brand_id
    , brand.brand_name 
    , product.product_id 
    , product.product_name
    , product_retail_price 
    , product_sales_amount 
    , product_revenue 
    , product_volume_sold
  FROM selected_columns
  LEFT JOIN store USING(store_id)
  LEFT JOIN category USING(product_category_id)
  LEFT JOIN brand USING(brand_id)
  LEFT JOIN product USING(product_id)
)
--cleaning store names for more precise analysis
, cleaned_store_name AS(
  SELECT 
    store_id
    , store_name
    , CASE
        WHEN STRPOS(store_name, ' #') <> 0 THEN SPLIT(store_name, ' #')[0]
        WHEN STRPOS(store_name, ' / ') <> 0 THEN SPLIT(store_name, ' / ')[0]
        ELSE SPLIT(store_name, '(')[0]
      END AS store_name_1
  FROM deduplicated_data
)
--continuing cleaning process
, cleaned_store_names_cont AS(
  SELECT
    store_id
    , store_name_1
    , CASE
        WHEN STRPOS(store_name_1, ' (') <> 0 THEN SPLIT(store_name_1, ' (')[0]
        ELSE SPLIT(store_name_1, ' #')[0]
      END AS store_name_2
  FROM cleaned_store_name
)
--continuing cleaning process
, cleaned_store_names_cont_1 AS(
  SELECT
    store_id
    , store_name_2
    , CASE
        WHEN STRPOS(store_name_2, ' /') <> 0 THEN SPLIT(store_name_2, ' /')[0]
        ELSE SPLIT(store_name_2, ' #')[0]
      END AS store_name_3
  FROM cleaned_store_names_cont
)
--continuing cleaning process
, cleaned_store_names_cont_2 AS(
  SELECT
    store_id
    , store_name_3
    , CASE
        WHEN STRPOS(store_name_3, ' #') <> 0 THEN SPLIT(store_name_3, ' #')[0]
        ELSE SPLIT(store_name_3, ' / ')[0]
      END AS company_name
  FROM cleaned_store_names_cont_1
)
--grouping for easier references
, grouped_store AS(
  SELECT  
    store_id 
    , company_name
  FROM cleaned_store_names_cont_2
  GROUP BY 1, 2
)

--final table
SELECT 
  invoice_item_id
  , order_date
  , store_id 
  , company_name 
  , city
  , county_id 
  , county
  , product_category_id
  , product_category 
  , brand_id
  , brand_name 
  , product_id 
  , product_name
  , product_retail_price 
  , product_sales_amount 
  , product_revenue 
  , product_volume_sold
FROM deduplicated_data
LEFT JOIN grouped_store USING (store_id)
