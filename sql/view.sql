create or replace view v_order_revenue as
select oi.order_id,
       sum(oi.price) as revenue,
       sum(oi.freight_value) as freight,
       count(*) as items
from order_items oi
join orders o on o.order_id = oi.order_id
where o.order_status = 'delivered'
group by oi.order_id;


create or replace view v_customer_orders as
select c.customer_unique_id,
       count(*) as delivered_orders,
       min(o.order_purchase_timestamp) as first_order,
       max(o.order_purchase_timestamp) as last_order
from orders o
join customers c on c.customer_id = o.customer_id
where o.order_status = 'delivered'
group by c.customer_unique_id;

