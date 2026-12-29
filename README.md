# Delivery performance analysis in SQL

A SQL analysis of 96,203 delivered orders from Olist, a Brazilian online marketplace (January 2017 to August 2018).

![Late orders by month, by state, and average review score by delivery result](images/summary.png)

**Tools:** SQL (SQLite), DB Browser for SQLite, Python to load the CSV files

## Business problem

A logistics manager at an online marketplace asks: "Where are we breaking our delivery promise, who should fix it, and does it matter to customers?" The manager is a scenario for this portfolio project. The orders are real.

## Key results

| KPI | Result |
| --- | --- |
| On-time rate, delivered orders | 93.2% |
| On-time rate if orders that never arrived count as late | 91.6% |
| Late orders | 6,531 |
| Average delivery time | 12.5 days |
| Average promised time | 24.3 days |
| Average delay when late | 10.6 days |

- **Three months hold almost half of the problem.** November 2017, February 2018 and March 2018 had 21.7% of all orders, but 48.4% of all late orders.
- **Most delay builds up after the seller hands over the parcel.** Late orders spent 27.9 days with the carrier on average, against 8.0 days for on-time orders. In 72.2% of late orders with one seller and a valid deadline, the seller had shipped in time.
- **Sellers still matter.** When the seller shipped after the deadline, 21.1% of those orders arrived late. When the seller shipped in time, only 5.4% did.
- **Rio de Janeiro has the largest excess of late orders.** 12.1% of orders to Rio were late, against 6.8% in the whole country. That is about 659 more late orders than expected for its size. In the three worst months, 31.2% were late.
- **Late orders have much lower reviews, mostly written while the customer is still waiting.** The average score is 4.29 when on time and 2.10 when 4 to 7 days late. In that late group, 77.3% reviewed before the parcel arrived and gave 1.64 on average. Those who reviewed after delivery gave 3.69.

## Recommendations

1. Review carrier performance on deliveries to Rio de Janeiro first.
2. Extend promised dates when carrier times start to rise. In March 2018 the average promise was 22.7 days, shorter than in January (26.9), while carrier time was longer.
3. Follow up with sellers that often miss the shipping deadline, starting with the list in [`results/q5c.csv`](results/q5c.csv). Rank sellers by missed deadlines, not by late orders, because late orders also depend on the carrier.
4. Contact customers before the promised date passes, and send the review request only after delivery.

## Data cleaning

| Step | Orders |
| --- | --- |
| All orders | 99,441 |
| Not delivered (shipped, cancelled, unavailable and others) | -2,963 |
| Delivered but no delivery date | -8 |
| Outside January 2017 to August 2018 (incomplete months) | -267 |
| Orders analysed | 96,203 |

- **Late means a later date, not a later time.** The promised date is always stored as midnight. Comparing full timestamps would count 7,822 late orders instead of 6,531.
- **One row per order.** Items and reviews are reduced to one row per order before joining, so no order is counted twice.
- **Unknown is not guessed.** Missed shipping deadlines are left empty for orders with several sellers, a missing handover date or a deadline later than the promised delivery date.
- **Impossible dates.** Orders with a carrier date before purchase or after delivery stay in the late rate but are left out of the stage times.

## SQL techniques

Joins, common table expressions, window functions (`LAG`, `RANK`, `ROW_NUMBER`, running totals), conditional aggregation, date calculations and data quality checks.

## Files

- [`sql/01_data_quality_checks.sql`](sql/01_data_quality_checks.sql): checks before cleaning
- [`sql/02_clean_tables.sql`](sql/02_clean_tables.sql): builds the clean `deliveries` table and the cleaning log
- [`sql/03_analysis.sql`](sql/03_analysis.sql): one query per business question
- [`results/`](results): the output of each analysis query
- [`load_data.py`](load_data.py): loads the CSV files into a database

## How to run it

1. Download the CSV files from the source below into a folder named `data`.
2. Run `python load_data.py data olist.db`.
3. Open `olist.db` in DB Browser for SQLite and run the three SQL files in order.

## Limitations

- The data has no carrier names, so carriers cannot be compared.
- Lower reviews go together with late delivery. This does not prove that lateness alone caused them.
- Delivery dates are recorded per order, so seller results use only orders with one seller.
- The main late rate covers delivered orders only. Another 1,699 orders were not delivered, cancelled or marked unavailable, although their promised date had passed.
- "Seller shipped in time" does not prove the carrier was at fault. The promised date may have been too early.
- Seller time starts at purchase, so it includes the wait for payment approval.
- Low scores written before delivery may reflect the waiting rather than the product.
- The data ends in 2018 and describes one marketplace.

## Data source

Olist. *Olist public e-commerce dataset*. https://github.com/olist/work-at-olist-data. Published by Olist under the MIT License. The data is anonymised.
