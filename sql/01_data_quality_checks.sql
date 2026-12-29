-- 01 DATA QUALITY CHECKS
-- Look before cleaning. Nothing is changed in this file.

-- 1.1 How many orders are there, and is order_id really unique?
SELECT COUNT(*)                 AS rows_in_table,
       COUNT(DISTINCT order_id) AS unique_orders
FROM olist_orders_dataset;

-- 1.2 What happened to the orders? Only delivered orders can be on time or late.
SELECT order_status,
       COUNT(*) AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders
FROM olist_orders_dataset
GROUP BY order_status
ORDER BY orders DESC;

-- 1.3 Which months are complete enough to analyse?
SELECT SUBSTR(order_purchase_timestamp, 1, 7) AS purchase_month,
       COUNT(*) AS orders
FROM olist_orders_dataset
GROUP BY purchase_month
ORDER BY purchase_month;

-- 1.4 Missing dates among delivered orders (empty text means missing)
SELECT COUNT(*) AS delivered_orders,
       SUM(order_approved_at = '')             AS no_approval_date,
       SUM(order_delivered_carrier_date = '')  AS no_carrier_date,
       SUM(order_delivered_customer_date = '') AS no_delivery_date
FROM olist_orders_dataset
WHERE order_status = 'delivered';

-- 1.5 Dates in an impossible order among delivered orders
SELECT SUM(order_delivered_carrier_date  < order_purchase_timestamp)     AS shipped_before_purchase,
       SUM(order_delivered_carrier_date  < order_approved_at)            AS shipped_before_approval,
       SUM(order_delivered_customer_date < order_delivered_carrier_date) AS delivered_before_shipped
FROM olist_orders_dataset
WHERE order_status = 'delivered'
  AND order_approved_at <> ''
  AND order_delivered_carrier_date <> ''
  AND order_delivered_customer_date <> '';

-- 1.6 Does the promised date include a time of day?
-- It is always midnight, so comparing full timestamps would wrongly call a parcel
-- late when it arrived during the promised day. We must compare dates only.
SELECT SUBSTR(order_estimated_delivery_date, 12) AS time_part,
       COUNT(*) AS orders
FROM olist_orders_dataset
GROUP BY time_part;

-- 1.7 Orders with more than one review, or with several sellers.
-- Joining these tables directly would count such orders more than once.
SELECT (SELECT COUNT(*) FROM (SELECT order_id FROM olist_order_reviews_dataset
                              GROUP BY order_id HAVING COUNT(*) > 1)) AS orders_with_several_reviews,
       (SELECT COUNT(*) FROM (SELECT order_id FROM olist_order_items_dataset
                              GROUP BY order_id HAVING COUNT(DISTINCT seller_id) > 1)) AS orders_with_several_sellers;

-- 1.8 Were reviews written before the parcel arrived?
-- If so, the score describes the waiting, not the product.
SELECT CASE WHEN DATE(o.order_delivered_customer_date) > DATE(o.order_estimated_delivery_date)
            THEN 'Late' ELSE 'On time' END AS result,
       COUNT(*) AS reviews,
       SUM(r.review_answer_timestamp < o.order_delivered_customer_date) AS written_before_delivery
FROM olist_orders_dataset AS o
JOIN olist_order_reviews_dataset AS r ON r.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date <> ''
GROUP BY result;

-- 1.9 Shipping deadlines that make no sense: later than the day promised to the customer
SELECT COUNT(DISTINCT i.order_id)  AS orders_with_deadline_after_promise,
       MAX(i.shipping_limit_date)  AS latest_deadline
FROM olist_order_items_dataset AS i
JOIN olist_orders_dataset      AS o ON o.order_id = i.order_id
WHERE o.order_status = 'delivered'
  AND DATE(i.shipping_limit_date) > DATE(o.order_estimated_delivery_date);
