-- 02 CLEAN TABLES
-- Builds one table, deliveries, with exactly one row per delivered order.
-- The raw tables stay untouched. Safe to run again.

DROP TABLE IF EXISTS deliveries;

CREATE TABLE deliveries AS
WITH items AS (
    -- Items are one row per product, so bring them up to one row per order.
    SELECT order_id,
           COUNT(DISTINCT seller_id)        AS seller_count,
           MIN(seller_id)                   AS seller_id,        -- only used when seller_count = 1
           MAX(shipping_limit_date)         AS ship_deadline,
           SUM(CAST(price AS REAL))         AS product_value,
           SUM(CAST(freight_value AS REAL)) AS freight_value
    FROM olist_order_items_dataset
    GROUP BY order_id
),
latest_review AS (
    -- Some orders have several reviews. Keep the most recent answer.
    SELECT order_id,
           CAST(review_score AS INTEGER) AS review_score,
           review_answer_timestamp,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY review_answer_timestamp DESC, review_id) AS review_rank
    FROM olist_order_reviews_dataset
)
SELECT o.order_id,
       SUBSTR(o.order_purchase_timestamp, 1, 7)     AS purchase_month,
       o.order_purchase_timestamp                   AS purchased_at,
       NULLIF(o.order_delivered_carrier_date, '')   AS shipped_at,
       o.order_delivered_customer_date              AS delivered_at,
       DATE(o.order_estimated_delivery_date)        AS promised_date,
       i.ship_deadline,
       c.customer_state,
       s.seller_state,
       i.seller_count,
       CASE WHEN i.seller_count = 1 THEN i.seller_id END AS seller_id,
       i.product_value,
       i.freight_value,
       r.review_score,
       -- 1 = the customer wrote the review while still waiting for the parcel
       CASE WHEN r.review_score IS NULL THEN NULL
            WHEN r.review_answer_timestamp < o.order_delivered_customer_date THEN 1
            ELSE 0 END                              AS reviewed_before_delivery,

       -- Days late: positive = late, zero or negative = on time. Dates only, no time of day.
       CAST(JULIANDAY(DATE(o.order_delivered_customer_date))
          - JULIANDAY(DATE(o.order_estimated_delivery_date)) AS INTEGER) AS days_late,
       CASE WHEN DATE(o.order_delivered_customer_date)
               > DATE(o.order_estimated_delivery_date) THEN 1 ELSE 0 END AS is_late,

       JULIANDAY(o.order_delivered_customer_date)
         - JULIANDAY(o.order_purchase_timestamp)                         AS total_days,
       JULIANDAY(DATE(o.order_estimated_delivery_date))
         - JULIANDAY(DATE(o.order_purchase_timestamp))                   AS promised_days,

       -- The two stages are filled in only when the three dates are in a possible order.
       -- seller_days starts at purchase, so it includes the wait for payment approval.
       CASE WHEN o.order_delivered_carrier_date >= o.order_purchase_timestamp
             AND o.order_delivered_carrier_date <= o.order_delivered_customer_date
            THEN JULIANDAY(o.order_delivered_carrier_date)
               - JULIANDAY(o.order_purchase_timestamp) END               AS seller_days,
       CASE WHEN o.order_delivered_carrier_date >= o.order_purchase_timestamp
             AND o.order_delivered_carrier_date <= o.order_delivered_customer_date
            THEN JULIANDAY(o.order_delivered_customer_date)
               - JULIANDAY(o.order_delivered_carrier_date) END           AS carrier_days,

       -- Did the seller hand the parcel to the carrier after its deadline?
       -- NULL (unknown) when the order has several sellers, the handover date is missing,
       -- or the deadline is later than the day promised to the customer.
       CASE WHEN i.seller_count > 1 THEN NULL
            WHEN o.order_delivered_carrier_date = '' THEN NULL
            WHEN DATE(i.ship_deadline) > DATE(o.order_estimated_delivery_date) THEN NULL
            WHEN o.order_delivered_carrier_date > i.ship_deadline THEN 1
            ELSE 0 END                                                   AS seller_missed_deadline
FROM olist_orders_dataset AS o
JOIN items                   AS i ON i.order_id = o.order_id
JOIN olist_customers_dataset AS c ON c.customer_id = o.customer_id
LEFT JOIN olist_sellers_dataset AS s ON s.seller_id = i.seller_id AND i.seller_count = 1
LEFT JOIN latest_review         AS r ON r.order_id = o.order_id AND r.review_rank = 1
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date <> ''
  AND o.order_purchase_timestamp >= '2017-01-01'
  AND o.order_purchase_timestamp <  '2018-09-01';

-- 2.1 Cleaning log: every excluded order is accounted for.
-- The text in quotes is only a label. A minus sign means "removed", so the column adds up.
SELECT 'Start: all orders' AS step, COUNT(*) AS orders FROM olist_orders_dataset
UNION ALL
SELECT 'Removed: not delivered', -COUNT(*) FROM olist_orders_dataset
WHERE order_status <> 'delivered'
UNION ALL
SELECT 'Removed: delivered but no delivery date', -COUNT(*) FROM olist_orders_dataset
WHERE order_status = 'delivered' AND order_delivered_customer_date = ''
UNION ALL
SELECT 'Removed: purchased outside January 2017 to August 2018', -COUNT(*) FROM olist_orders_dataset
WHERE order_status = 'delivered' AND order_delivered_customer_date <> ''
  AND (order_purchase_timestamp < '2017-01-01' OR order_purchase_timestamp >= '2018-09-01')
UNION ALL
SELECT 'Left: orders analysed', COUNT(*) FROM deliveries;

-- 2.2 Check: one row per order. Both numbers must be equal.
SELECT COUNT(*) AS rows_in_table, COUNT(DISTINCT order_id) AS unique_orders
FROM deliveries;
