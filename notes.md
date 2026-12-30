## Decisions

- Use customer_unique_id, not customer_id, to identify customers. customer_id is generated per order, so it would make every customer look like a one-time buyer.
- Renamed product_name_lenght and product_description_lenght to ..._length (typo in the source file). Columns are loaded by position, so the CSV header doesn't need to match.
- Zip prefixes are varchar(5), not numbers, so leading zeros like 09790 are kept.
- Delivery date columns in orders allow NULL, because canceled or in-transit orders have no delivery date.
- order_items and order_payments use two-column primary keys (order_id plus the item or payment number), because order_id alone repeats.
- order_reviews has a composite primary key (review_id, order_id). geolocation has no primary key, because it has many rows per zip prefix.
- Added foreign key order_reviews.order_id to orders after confirming 0 reviews without an order. MySQL keeps an index on order_id for it.
- No foreign key from products to category_translation, because some categories have no translation. Checked after loading: 2 categories are missing (13 products), so the decision stands.
- Converted 610 empty product categories to NULL. Label them 'unknown' only in reports.
- Category names in reports: English name, else Portuguese name, else 'unknown' (coalesce). The translation table is not edited.
- Did not delete the repeated review_ids; they are different orders sharing one review. Tested that (review_id, order_id) is unique (99,224 distinct pairs for 99,224 rows) before adding the composite key. Phase 7 still needs one review per order.
- Some orders have more than one review (551 extra reviews, see Data issues). Kept every row. Phase 7 keeps one review per order (ROW_NUMBER, latest by review_answer_timestamp) before joining to orders.
- Revenue and retention use delivered orders only (96,478 of 99,441 orders; 2,963 excluded).
- Revenue = sum of price for delivered orders, freight excluded and kept separate (test both ways in Phase 4). Orders for AOV are counted from v_order_revenue so numerator and denominator come from the same set.
- Kept all 23 delivered orders with missing dates and all orders with out-of-order dates. Excluded them only from approval-time and delivery-time calculations. Delivery time = purchase to customer delivery, because the courier date is the unreliable timestamp.
- Kept the 249 orders where items total and payments differ by more than 1 (232 paid more, 17 paid less), and the 9 zero-value payments. Revenue is based on order_items, so neither affects it.
- Kept every item, including the highest prices (top price 6,735.00). The top 10 prices are ordinary retail figures in categories that sell expensive goods. Because a few big items pull the average up, use the median or compare categories separately when comparing prices.
- Month-by-month trends use 2017-01 to 2018-08 only. 2016 and 2018-09/10 are incomplete. Nothing is deleted: those 349 orders stay in totals and customer counts.
- Skipped checks for items or payments with no order, and duplicates in customers, sellers and products, because primary and foreign keys make them impossible.
- Two views in sql/view.sql: v_order_revenue (one row per delivered order) and v_customer_orders (one row per person, delivered orders only). Both live in the database, so any file can use them. Run order to rebuild: create-database, create-table, loading, cleaning, view.
- 02_load_data.sql corrected to match the loaded database (length spelling, data/raw paths, order_reviews escaped by '' and nullif). Full re-run test on olist_test pending.
- Never join order_items to order_payments directly: an order with several payment rows repeats each item and inflates revenue. Test: 13,813,828.71 against the correct 13,221,498.11, about 4.5% too high. Always reduce each table to one row per order (a view or CTE) before joining tables at different levels.
- Month-by-month revenue trends use 2017-01 to 2018-08 (20 months). The three 2016 months (1, 265 and 1 delivered orders) are too thin, and 2018-09 and 2018-10 have no delivered orders. Monthly revenue (4.2) adds up to the control total 13,221,498.11.


## Data issues

- geolocation: 19,234 "data truncated" notes on geolocation_lat during load, because some coordinates had more than 15 decimals (column was decimal(18,15)). Widened lat/lng to decimal(24,20) and reloaded; 0 warnings, 1,000,163 rows.
- products: 610 of 32,951 rows had product_category_name stored as '' instead of NULL, because NULLIF was only applied to numeric columns. Now NULL.
- products: 2 rows have no product_weight_g (NULL). 4 rows have product_weight_g = 0, which is not a real weight. Exclude them from any weight-based analysis.
- products: 2 categories have no English name: pc_gamer (3 products) and portateis_cozinha_e_preparadores_de_alimentos (10 products).
- order_reviews: review_id is not unique. 99,224 rows but only 98,410 distinct review_ids (814 extra rows). Sampled ID 1fb4ddc9... appears on 3 different orders with the same score and date, so it is one review linked to several orders, not a duplicate row.
- order_reviews: 98,673 orders have a review, so 551 extra reviews. 98,126 orders have 1 review, 543 have 2, 4 have 3 (547 orders, about 0.55%). 768 orders have no review (99,441 minus 98,673, worked out by hand).
- customers: 99,441 customer_ids but 96,096 real people (3,345 extra ids).
- orders: 2,963 orders (about 3%) are not delivered and are excluded from revenue.
- orders: 23 delivered orders have date gaps (14 missing approval date, from Jan-Feb 2017; 8 missing delivery date, 6 from Jun-Jul 2018 and 2 from 2017 (May, Nov); 2 missing carrier date; 1 order is missing two dates). The gaps cluster by date, so they look like source recording gaps.
- orders: of 1,359 orders with courier date before approval date, 242 differ by under 1 hour, 659 by 1 to 24 hours, 444 by 1 to 7 days, and 14 by over 7 days (max about 171 days).
- orders: 23 delivered orders have a delivery date earlier than the courier date. Gaps range from 0 to 386 hours (about 16 days); 7 are 5 to 8 days. The purchase date is the earliest date in every case, so the courier date is the likely bad timestamp.
- orders: 775 orders (about 0.78%) have no items: unavailable 603, canceled 164, created 5, invoiced 2, shipped 1. None is delivered, so no revenue is affected. One shipped order with no items is unexplained.
- orders: 166 orders (0.17%) have a courier date before the purchase date. Estimated delivery is never before purchase. With the earlier findings, the courier date is the unreliable timestamp and is not used in any calculation.
- orders per month: no orders in 2016-11. Thin months: 2016-09 (4), 2016-10 (324), 2016-12 (1), 2018-09 (16), 2018-10 (4). Orders ramp up from 800 in 2017-01 to 7,000+ a month by early 2018 (business growth, not missing data). 2017-11 is a spike at 7,544.
- order_payments: payment types are credit_card 76,795, boleto 19,784, voucher 5,775, debit_card 1,529, not_defined 3 (103,886 in all). 9 payments have value 0 (6 voucher, 3 not_defined; every not_defined payment is 0).
- items against payments: of 98,665 orders compared, 249 (about 0.25%) differ by more than 1. 232 were paid more (gap avg 13.21, max 182.81), 17 paid less (avg 11.62, max 51.62). Paid more fits instalment charges (not verified against payment_installments).
- delivered order bfbd0f9bdef84302105ad712db648a6c has items but no payment row. It still counts as revenue.
- order_items: price min 0.85, avg 120.65, max 6,735.00, no zero prices. Freight min 0.00, avg 19.99, max 409.68 (0.00 is free shipping).
- early retention hint: 96,478 delivered orders over 93,358 people leaves 3,120 extra orders by returning people, so at most 3,120 people repeat (an upper limit of about 3.3%, worked out by hand). The exact repeat rate comes in Phase 5.
- Delivered revenue grows from 111,798 (2017-01) to a peak of 987,765 (2017-11), then holds at 826k to 978k a month in 2018. AOV stays between 124 and 149, so growth came from more orders, not bigger baskets. The 2017-11 spike is probably Black Friday, which this data does not confirm.


## TO check later

- Row counts took 14 to 58 sec on small tables, likely cold disk reads. Measure with EXPLAIN in the indexing phase.
- Slow queries to time (run three times) and EXPLAIN in Phase 6: the items-vs-payments CTE comparison (1 min 33 s), and selects from v_order_revenue (21 s to 1 min 33 s). Creating v_order_revenue took 31 s.
- Slow queries: the fan-out test took 1 min 24 s and the monthly revenue query 1 min 42.8 s, because the view re-sums every item on each read. Measure with EXPLAIN in Phase 6.
