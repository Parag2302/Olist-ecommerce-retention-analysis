-- Olist investigation queries, in the order of the project tracker (A to K, then 3.1 second query).
-- The join-based checks (L orders without items, M reviews without an order, 3.1 itemless orders by status) are in joins.sql.
-- Every query is read-only. Results are in the comments below each query.
use olist;


-- A. Blank vs NULL categories: a blank text and a NULL behave differently, so count both
select count(*) as blank_categories from products where product_category_name = '';
select count(*) as null_categories from products where product_category_name is null;
-- result: 610 blank, 0 NULL
-- fix (saved in cleaning.sql): update products set product_category_name = null where product_category_name = '';


-- B. Is review_id unique? A primary key must never repeat, so test before adding one
select count(*) as total_rows, count(distinct review_id) as distinct_review_ids
from order_reviews;
-- result: 99,224 rows, 98,410 distinct (814 extra)


-- C. Which review_ids repeat? The count says they repeat, not which ones
select review_id, count(*) as times
from order_reviews
group by review_id
having count(*) > 1
order by times desc
limit 5;
-- result: the most repeated IDs appear 3 times


-- D. Why do they repeat? Look at the rows of one repeated ID, then test the pair
select review_id, order_id, review_score, review_creation_date
from order_reviews
where review_id = '1fb4ddc969e6bea80e38deec00393a6f';
-- result: 3 rows, same score and date, 3 different orders

select count(*) as total_rows, count(distinct review_id, order_id) as distinct_pairs
from order_reviews;
-- result: 99,224 of 99,224 -> composite primary key (review_id, order_id)


-- E. Orders by status: revenue and retention use delivered orders only
select order_status, count(*) as total
from orders
group by order_status
order by total desc;
-- result: delivered 96,478; shipped 1,107; canceled 625; unavailable 609; invoiced 314;
--         processing 301; created 5; approved 2


-- F. NULL dates per status: a missing date that breaks the status is suspicious
select order_status,
       count(*) as total,
       sum(order_approved_at is null) as no_approved,
       sum(order_delivered_carrier_date is null) as no_carrier,
       sum(order_delivered_customer_date is null) as no_delivered
from orders
group by order_status
order by total desc;
-- result: NULLs on non-delivered orders match their stage; 23 delivered orders have gaps


-- G. The delivered orders with missing dates
select order_id, order_purchase_timestamp, order_approved_at,
       order_delivered_carrier_date, order_delivered_customer_date
from orders
where order_status = 'delivered'
  and (order_approved_at is null
       or order_delivered_carrier_date is null
       or order_delivered_customer_date is null);
-- result: 23 orders, clustered by date (Jan-Feb 2017, Jun-Jul 2018) -> source recording gaps


-- H. Impossible date order
select count(*) as total_orders,
       sum(order_approved_at < order_purchase_timestamp) as approved_before_purchase,
       sum(order_delivered_carrier_date < order_approved_at) as carrier_before_approved,
       sum(order_delivered_customer_date < order_delivered_carrier_date) as delivered_before_carrier,
       sum(order_delivered_customer_date < order_purchase_timestamp) as delivered_before_purchase
from orders;
-- result: approved before purchase 0; carrier before approval 1,359; delivered before carrier 23;
--         delivered before purchase 0


-- I. How big are the 1,359 gaps (courier date before approval date)?
select count(*) as orders,
       min(timestampdiff(minute, order_delivered_carrier_date, order_approved_at)) as min_minutes,
       round(avg(timestampdiff(minute, order_delivered_carrier_date, order_approved_at))) as avg_minutes,
       max(timestampdiff(minute, order_delivered_carrier_date, order_approved_at)) as max_minutes
from orders
where order_delivered_carrier_date < order_approved_at;
-- result: 1,359 orders; min 0; avg 1,485 minutes (about 1 day); max 246,555 minutes (about 171 days)


-- J. Gap buckets: the range does not show how the rows are spread
select case
         when timestampdiff(minute, order_delivered_carrier_date, order_approved_at) < 60 then '1. under 1 hour'
         when timestampdiff(minute, order_delivered_carrier_date, order_approved_at) < 1440 then '2. 1 to 24 hours'
         when timestampdiff(minute, order_delivered_carrier_date, order_approved_at) < 10080 then '3. 1 to 7 days'
         else '4. over 7 days'
       end as gap_size,
       count(*) as orders
from orders
where order_delivered_carrier_date < order_approved_at
group by gap_size
order by gap_size;
-- result: 242 / 659 / 444 / 14 (adds up to 1,359)


-- K. Delivered before the courier date: list the rows to see which date is the bad one
select order_id, order_status,
       order_purchase_timestamp,
       order_delivered_carrier_date,
       order_delivered_customer_date,
       timestampdiff(hour, order_delivered_customer_date, order_delivered_carrier_date) as hours_early
from orders
where order_delivered_customer_date < order_delivered_carrier_date
order by hours_early desc;
-- result: 23 delivered orders, gaps from 0 to 386 hours; purchase is the earliest date in every case


-- 3.1 Second query: is the purchase date always the earliest date?
select count(*) as total_orders,
       sum(order_delivered_carrier_date < order_purchase_timestamp) as carrier_before_purchase,
       sum(order_estimated_delivery_date < order_purchase_timestamp) as estimate_before_purchase
from orders;
-- result: 99,441 orders; 166 courier before purchase (0.17%); 0 estimated before purchase
-- decision: keep and flag, the courier date is already excluded from every calculation