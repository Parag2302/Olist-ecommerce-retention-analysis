-- fan out test

select sum(oi.price) as inflated_revenue
from order_items oi
join orders o on o.order_id = oi.order_id
join order_payments op on op.order_id = oi.order_id
where o.order_status = 'delivered';


-- monthly revenue 

with monthly as (
  select date_format(o.order_purchase_timestamp, '%Y-%m') as ym,
    count(*) as orders,
    sum(r.revenue) as revenue
  from v_order_revenue r
  join orders o on o.order_id = r.order_id
  group by ym with rollup
)
select coalesce(ym, 'TOTAL') as month,
  orders,
  round(revenue, 2) as revenue,
  round(revenue / orders, 2) as aov
from monthly
order by ym is null, ym;