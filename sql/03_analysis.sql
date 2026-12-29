-- 03 ANALYSIS
-- Each query answers one business question from the deliveries table.

-- Q1a. How well do we keep our delivery promise?
-- Covers delivered orders only. Q1b shows what happens if we add orders that never arrived.
SELECT COUNT(*)                                             AS delivered_orders,
       ROUND(100.0 * AVG(1 - is_late), 1)                   AS on_time_pct,
       SUM(is_late)                                         AS late_orders,
       ROUND(AVG(total_days), 1)                            AS avg_delivery_days,
       ROUND(AVG(promised_days), 1)                         AS avg_promised_days,
       ROUND(AVG(CASE WHEN is_late = 1 THEN days_late END), 1) AS avg_days_late_when_late
FROM deliveries;

-- Q1b. What if orders that never arrived also count as late?
-- These orders were not delivered, cancelled or marked unavailable, and their promised date has passed.
WITH never_arrived AS (
    SELECT COUNT(*) AS orders
    FROM olist_orders_dataset
    WHERE order_status IN ('created', 'approved', 'invoiced', 'processing', 'shipped')
      AND order_purchase_timestamp >= '2017-01-01'
      AND order_purchase_timestamp <  '2018-09-01'
      AND DATE(order_estimated_delivery_date) < (SELECT DATE(MAX(delivered_at)) FROM deliveries)
),
delivered AS (
    SELECT COUNT(*) AS orders, SUM(is_late) AS late_orders FROM deliveries
)
SELECT n.orders AS never_arrived,
       ROUND(100.0 * (d.orders - d.late_orders) / d.orders, 1)              AS on_time_pct_delivered_only,
       ROUND(100.0 * (d.orders - d.late_orders) / (d.orders + n.orders), 1) AS on_time_pct_with_never_arrived
FROM delivered AS d
CROSS JOIN never_arrived AS n;

-- Q2a. Is it getting better or worse?
-- The month is when the customer bought, not when the parcel arrived.
WITH monthly AS (
    SELECT purchase_month,
           COUNT(*)             AS orders,
           100.0 * AVG(is_late) AS late_pct,
           AVG(total_days)      AS avg_delivery_days
    FROM deliveries
    GROUP BY purchase_month
)
SELECT purchase_month,
       orders,
       ROUND(late_pct, 1)          AS late_pct,
       ROUND(late_pct - LAG(late_pct) OVER (ORDER BY purchase_month), 1) AS change_in_points,
       ROUND(avg_delivery_days, 1) AS avg_delivery_days
FROM monthly
ORDER BY purchase_month;

-- Q2b. How much do the three worst months matter?
-- The months were picked from Q2a because they are the worst, so this measures how
-- concentrated the problem is. It does not explain why it happened.
SELECT CASE WHEN purchase_month IN ('2017-11', '2018-02', '2018-03')
            THEN 'Three worst months' ELSE 'Other 17 months' END AS period,
       COUNT(*)                       AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)         AS share_of_orders_pct,
       SUM(is_late)                   AS late_orders,
       ROUND(100.0 * SUM(is_late) / SUM(SUM(is_late)) OVER (), 1) AS share_of_late_pct
FROM deliveries
GROUP BY period;

-- Q3a. Where does the time go: before or after the parcel reaches the carrier?
-- Late orders are slower by definition. The useful part is which stage adds the extra days.
SELECT CASE is_late WHEN 1 THEN 'Late' ELSE 'On time' END AS result,
       COUNT(*)                    AS orders,
       ROUND(AVG(seller_days), 1)  AS avg_seller_days,
       ROUND(AVG(carrier_days), 1) AS avg_carrier_days
FROM deliveries
WHERE seller_days IS NOT NULL
GROUP BY is_late;

-- Q3b. When a parcel is late, had the seller already missed the shipping deadline?
-- Only orders where this is known: one seller and a sensible deadline.
-- "In time" does not prove the carrier failed: the promised date may have been too early.
SELECT CASE seller_missed_deadline WHEN 1 THEN 'Seller shipped after deadline'
                                   ELSE 'Seller shipped in time' END AS seller_result,
       COUNT(*)                       AS orders,
       SUM(is_late)                   AS late_orders,
       ROUND(100.0 * AVG(is_late), 1) AS late_pct,
       ROUND(100.0 * SUM(is_late) / SUM(SUM(is_late)) OVER (), 1) AS share_of_all_late_pct
FROM deliveries
WHERE seller_missed_deadline IS NOT NULL
GROUP BY seller_missed_deadline;

-- Q3c. In the worst months, which stage got slower?
SELECT purchase_month,
       COUNT(*)                       AS orders,
       ROUND(100.0 * AVG(is_late), 1) AS late_pct,
       ROUND(AVG(promised_days), 1)   AS avg_promised_days,
       ROUND(AVG(seller_days), 1)     AS avg_seller_days,
       ROUND(AVG(carrier_days), 1)    AS avg_carrier_days
FROM deliveries
WHERE purchase_month BETWEEN '2017-10' AND '2018-04'
GROUP BY purchase_month
ORDER BY purchase_month;

-- Q4a. Which customer states have the biggest problem?
-- expected_late_orders = late orders if the state had the overall late rate.
-- extra_late_orders    = actual minus expected. Negative means better than average.
-- Be careful with the rate and rank of states with few orders (RR, AP and AC have under 100).
WITH overall AS (
    SELECT AVG(is_late) AS late_rate FROM deliveries
)
SELECT d.customer_state,
       COUNT(*)                         AS orders,
       SUM(d.is_late)                   AS late_orders,
       ROUND(100.0 * AVG(d.is_late), 1) AS late_pct,
       ROUND(AVG(d.total_days), 1)      AS avg_delivery_days,
       ROUND(COUNT(*) * o.late_rate)                  AS expected_late_orders,
       ROUND(SUM(d.is_late) - COUNT(*) * o.late_rate) AS extra_late_orders,
       RANK() OVER (ORDER BY AVG(d.is_late) DESC)     AS late_rate_rank
FROM deliveries AS d
CROSS JOIN overall AS o
GROUP BY d.customer_state
ORDER BY extra_late_orders DESC;

-- Q4b. Is Rio de Janeiro (RJ) worse all the time, or only in the worst months?
SELECT CASE WHEN purchase_month IN ('2017-11', '2018-02', '2018-03')
            THEN 'Three worst months' ELSE 'Other 17 months' END AS period,
       CASE customer_state WHEN 'RJ' THEN 'Rio de Janeiro' ELSE 'All other states' END AS region,
       COUNT(*)                       AS orders,
       ROUND(100.0 * AVG(is_late), 1) AS late_pct
FROM deliveries
GROUP BY period, region
ORDER BY period, region;

-- Q5a. Are late orders concentrated in a few sellers?
-- Single-seller orders only, because the delivery dates are recorded per order.
-- Compare their share of late orders with their share of all orders: big sellers
-- have more late orders simply because they ship more.
WITH sellers AS (
    SELECT seller_id, COUNT(*) AS orders, SUM(is_late) AS late_orders
    FROM deliveries
    WHERE seller_id IS NOT NULL
    GROUP BY seller_id
),
ranked AS (
    SELECT seller_id, orders, late_orders,
           ROW_NUMBER() OVER (ORDER BY late_orders DESC, seller_id) AS seller_rank,
           SUM(late_orders) OVER (ORDER BY late_orders DESC, seller_id) AS running_late,
           SUM(orders)      OVER (ORDER BY late_orders DESC, seller_id) AS running_orders,
           SUM(late_orders) OVER () AS all_late,
           SUM(orders)      OVER () AS all_orders,
           COUNT(*) OVER ()         AS all_sellers
    FROM sellers
)
SELECT MIN(seller_rank) AS sellers_with_half_of_late_orders,
       MAX(all_sellers) AS all_sellers,
       ROUND(100.0 * MIN(seller_rank) / MAX(all_sellers), 1) AS pct_of_sellers,
       ROUND(100.0 * MIN(running_orders) / MAX(all_orders), 1) AS their_share_of_all_orders_pct
FROM ranked
WHERE running_late >= 0.5 * all_late;

-- Q5b. Which sellers' customers get the most late orders?
-- Do not use this list to blame sellers: the delay may come from the carrier. See Q5c.
-- At least 100 orders, so that one bad week does not decide the ranking.
SELECT SUBSTR(seller_id, 1, 8)        AS seller,
       MAX(seller_state)              AS seller_state,
       COUNT(*)                       AS orders,
       SUM(is_late)                   AS late_orders,
       ROUND(100.0 * AVG(is_late), 1) AS late_pct,
       ROUND(100.0 * AVG(seller_missed_deadline), 1) AS missed_deadline_pct,
       ROUND(AVG(seller_days), 1)     AS avg_seller_days
FROM deliveries
WHERE seller_id IS NOT NULL
GROUP BY seller_id
HAVING COUNT(*) >= 100
ORDER BY AVG(is_late) DESC
LIMIT 10;

-- Q5c. Which sellers most often miss their shipping deadline?
-- Q5b shows where customers are affected most. This list shows what the seller controls.
SELECT SUBSTR(seller_id, 1, 8)        AS seller,
       MAX(seller_state)              AS seller_state,
       COUNT(*)                       AS orders,
       ROUND(100.0 * AVG(seller_missed_deadline), 1) AS missed_deadline_pct,
       ROUND(AVG(seller_days), 1)     AS avg_seller_days,
       ROUND(100.0 * AVG(is_late), 1) AS late_pct
FROM deliveries
WHERE seller_id IS NOT NULL
GROUP BY seller_id
HAVING COUNT(*) >= 100
ORDER BY AVG(seller_missed_deadline) DESC
LIMIT 10;

-- Q6a. How do review scores differ between on-time and late orders?
SELECT CASE WHEN days_late <= 0 THEN '1. On time'
            WHEN days_late <= 3 THEN '2. 1 to 3 days late'
            WHEN days_late <= 7 THEN '3. 4 to 7 days late'
            ELSE                     '4. 8 or more days late' END AS delivery_result,
       COUNT(*)                                AS reviewed_orders,
       ROUND(AVG(review_score), 2)             AS avg_review_score,
       ROUND(100.0 * AVG(review_score = 1), 1) AS one_star_pct
FROM deliveries
WHERE review_score IS NOT NULL
GROUP BY delivery_result
ORDER BY delivery_result;

-- Q6b. Are late customers unhappy with the result, or with the waiting?
-- Many late customers review before the parcel arrives, so split the scores by that.
SELECT CASE WHEN days_late <= 0 THEN '1. On time'
            WHEN days_late <= 3 THEN '2. 1 to 3 days late'
            WHEN days_late <= 7 THEN '3. 4 to 7 days late'
            ELSE                     '4. 8 or more days late' END AS delivery_result,
       COUNT(*)                                         AS reviewed_orders,
       ROUND(100.0 * AVG(reviewed_before_delivery), 1)  AS reviewed_before_delivery_pct,
       ROUND(AVG(CASE WHEN reviewed_before_delivery = 1 THEN review_score END), 2) AS avg_score_still_waiting,
       ROUND(AVG(CASE WHEN reviewed_before_delivery = 0 THEN review_score END), 2) AS avg_score_after_delivery
FROM deliveries
WHERE review_score IS NOT NULL
GROUP BY delivery_result
ORDER BY delivery_result;
