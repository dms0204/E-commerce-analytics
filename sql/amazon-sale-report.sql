USE ecommerce;

SELECT DISTINCT Status
FROM amazon_sales
ORDER BY Status;

CREATE OR REPLACE VIEW v_sales AS
SELECT
    s.*,
    CASE
        WHEN Status = 'Cancelled' THEN 'Cancelled'
        WHEN Status IN ('Shipped - Returned to Seller',
                        'Shipped - Returning to Seller',
                        'Shipped - Rejected by Buyer') THEN 'Returned'
        WHEN Status IN ('Shipped - Lost in Transit',
                        'Shipped - Damaged') THEN 'Lost/Damaged'
        WHEN Status LIKE 'Pending%' THEN 'Pending'
        ELSE 'Shipped/Delivered'
    END AS status_group
FROM amazon_sales AS s;

-- Check whether the data is corrected or not?
SELECT
    COUNT(*) AS total_lines,
    COUNT(DISTINCT `Order ID`) AS total_orders,
    MIN(`Date`) AS first_date,
    MAX(`Date`) AS last_date
FROM v_sales;
	
-- 1. Revenue and trend
-- 1.1 Daily revenue
SELECT
    DATE(`Date`) AS order_date,
    ROUND(SUM(Amount), 2) AS revenue,
    COUNT(DISTINCT `Order ID`) AS orders,
    ROUND(SUM(Amount) / COUNT(DISTINCT `Order ID`), 2) AS aov
FROM v_sales
WHERE status_group <> 'Cancelled'
GROUP BY DATE(`Date`)
ORDER BY order_date;

-- 2 special orders that we need to concentrate on
-- 2022-03-31	94810	140	677.21
-- 2022-06-29	410426	575	713.78

-- Check whether each week/month is fully covered by the data?
SELECT
    DATE_SUB(DATE(`Date`), INTERVAL WEEKDAY(`Date`) DAY) AS week_start,
    COUNT(DISTINCT DATE(`Date`)) AS days_with_data,
    CASE
        WHEN COUNT(DISTINCT DATE(`Date`)) = 7 THEN 'Full'
        ELSE 'Partial'
    END AS week_status
FROM v_sales
GROUP BY DATE_SUB(DATE(`Date`), INTERVAL WEEKDAY(`Date`) DAY)
ORDER BY week_start;

SELECT
    DATE_FORMAT(`Date`, '%Y-%m') AS order_month,
    COUNT(DISTINCT DATE(`Date`)) AS days_with_data,
    DAY(LAST_DAY(MIN(`Date`))) AS days_in_month,
    CASE
        WHEN COUNT(DISTINCT DATE(`Date`)) = DAY(LAST_DAY(MIN(`Date`))) THEN 'Full'
        ELSE 'Partial'
    END AS month_status
FROM v_sales
GROUP BY DATE_FORMAT(`Date`, '%Y-%m')
ORDER BY order_month;

-- 1.2 Weekly revenue
WITH weekly AS (
    SELECT
        DATE_SUB(DATE(`Date`), INTERVAL WEEKDAY(`Date`) DAY) AS week_start,
        COUNT(DISTINCT DATE(`Date`)) AS days_with_data,
        SUM(Amount) AS revenue,
        COUNT(DISTINCT `Order ID`) AS orders
    FROM v_sales
    WHERE status_group <> 'Cancelled'
    GROUP BY DATE_SUB(DATE(`Date`), INTERVAL WEEKDAY(`Date`) DAY)
)
SELECT
    week_start,
    days_with_data,
    ROUND(revenue, 2) AS revenue,
    ROUND(revenue - LAG(revenue) OVER (ORDER BY week_start), 2) AS revenue_change,
    ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY week_start))
			/ LAG(revenue) OVER (ORDER BY week_start), 2) AS revenue_change_percentage,
    orders,
    orders - LAG(orders) OVER (ORDER BY week_start) AS orders_change,
    ROUND(revenue / orders, 2) AS aov
FROM weekly
ORDER BY week_start;

-- 1.3 Monthly revenue
WITH monthly AS (
    SELECT
        DATE_FORMAT(`Date`, '%Y-%m') AS order_month,
        SUM(Amount) AS revenue,
        COUNT(DISTINCT `Order ID`) AS orders
    FROM v_sales
    WHERE status_group <> 'Cancelled'
    GROUP BY DATE_FORMAT(`Date`, '%Y-%m')
)
SELECT
    order_month,
    ROUND(revenue, 2) AS revenue,
    orders,
    ROUND(revenue / orders, 2) AS aov,
    ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY order_month))
              / LAG(revenue) OVER (ORDER BY order_month), 2) AS month_growth_percentage
FROM monthly
ORDER BY order_month;

-- 1.4 Revenue by day of week
SELECT
    DAYNAME(`Date`) AS weekday_name,
    ROUND(SUM(Amount), 2) AS revenue,
    COUNT(DISTINCT `Order ID`) AS orders,
    ROUND(SUM(Amount) / COUNT(DISTINCT `Order ID`), 2) AS aov
FROM v_sales
WHERE status_group <> 'Cancelled'
GROUP BY WEEKDAY(`Date`), DAYNAME(`Date`)
ORDER BY WEEKDAY(`Date`);

-- 2. Product
-- 2.1 Category performance: units, revenue and revenue share
SELECT Category, COUNT(*) AS total_lines
FROM v_sales
GROUP BY Category
ORDER BY total_lines DESC;

WITH category AS (
    SELECT
        Category,
        SUM(Qty) AS units,
        SUM(Amount) AS revenue,
        100 * SUM(Amount) / SUM(SUM(Amount)) OVER () AS percentage
    FROM v_sales
    WHERE status_group <> 'Cancelled'
    GROUP BY Category
)
SELECT
    CASE WHEN percentage < 1 THEN 'Other' ELSE Category END AS category_group,
    SUM(units) AS units,
    ROUND(SUM(revenue), 2) AS revenue,
    ROUND(SUM(percentage), 2) AS revenue_percentage
FROM category
GROUP BY category_group
ORDER BY revenue DESC;

-- 2.2 Top 10 SKUs by revenue, with share of total
SELECT
    SKU,
    SUM(Qty) AS units,
    ROUND(SUM(Amount), 2) AS revenue,
    ROUND(100 * SUM(Amount) / SUM(SUM(Amount)) OVER (), 2) AS revenue_share_percentage
FROM v_sales
WHERE status_group <> 'Cancelled'
GROUP BY SKU
ORDER BY revenue DESC
LIMIT 10;

-- 2.3 Pareto distribution: SKUs that make up 80% of revenue (shown only if there are few)
WITH c AS (
    SELECT
        SKU,
        SUM(Amount) AS revenue,
        SUM(SUM(Amount)) OVER (ORDER BY SUM(Amount) DESC, SKU) AS cum_revenue,
        SUM(SUM(Amount)) OVER () AS total_revenue
    FROM v_sales
    WHERE status_group <> 'Cancelled'
    GROUP BY SKU
),
top80 AS (
    SELECT
        SKU,
        ROUND(100 * revenue / total_revenue, 2) AS revenue_percentage,
        COUNT(*) OVER () AS skus_for_80percentage
    FROM c
    WHERE cum_revenue - revenue < 0.8 * total_revenue
)
SELECT * FROM top80
WHERE skus_for_80percentage <= 20;

-- 3. Cancellations and returns
-- 3.1 Overall funnel by status group
SELECT
    status_group,
    COUNT(*) AS total_lines,
    ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS percentage_of_lines
FROM v_sales
GROUP BY status_group
ORDER BY total_lines DESC;

-- 3.2 Cancellation rate by category
SELECT
    Category,
    COUNT(*) AS total_lines,
    SUM(status_group = 'Cancelled') AS cancelled_lines,
    ROUND(100 * SUM(status_group = 'Cancelled') / COUNT(*), 2) AS cancel_rate_percentage
FROM v_sales
GROUP BY Category
ORDER BY cancel_rate_percentage DESC;

-- 3.3 Return rate by category (denominator = shipped lines)
SELECT
    Category,
    SUM(status_group IN ('Shipped/Delivered', 'Returned', 'Lost/Damaged')) AS shipped_lines,
    SUM(status_group = 'Returned') AS returned_lines,
    ROUND(100 * SUM(status_group = 'Returned')
          / NULLIF(SUM(status_group IN ('Shipped/Delivered', 'Returned', 'Lost/Damaged')), 0), 2) AS return_rate_percentage
FROM v_sales
GROUP BY Category
ORDER BY return_rate_percentage DESC;

-- 3.4 Value of cancelled lines versus realized revenue
SELECT
    ROUND(SUM(CASE WHEN status_group = 'Cancelled'  THEN Amount ELSE 0 END), 2) AS cancelled_value,
    ROUND(SUM(CASE WHEN status_group <> 'Cancelled' THEN Amount ELSE 0 END), 2) AS realized_revenue,
    ROUND(100 * SUM(CASE WHEN status_group = 'Cancelled' THEN Amount ELSE 0 END)
              / SUM(Amount), 2) AS cancelled_percentage_of_total
FROM v_sales;

-- 4. Delivery operations
-- Which fulfilment setup cancels or returns less?
-- Compares Fulfilment (Amazon vs Merchant), service level (Standard vs
-- Expedited) and Easy Ship (fulfilled-by) in a single table.
WITH long_form AS (
    SELECT 'Fulfilment' AS dimension, Fulfilment AS dim_value, status_group FROM v_sales
    UNION ALL
    SELECT 'Service level' AS dimension, `ship-service-level` AS dim_value, status_group FROM v_sales
    UNION ALL
    SELECT 'Easy Ship' AS dimension, `fulfilled-by` AS dim_value, status_group FROM v_sales
)
SELECT
    dimension,
    dim_value,
    COUNT(*) AS total_lines,
    ROUND(100 * SUM(status_group = 'Cancelled') / COUNT(*), 2) AS cancel_rate_percentage,
    ROUND(100 * SUM(status_group = 'Returned')
          / NULLIF(SUM(status_group IN ('Shipped/Delivered', 'Returned', 'Lost/Damaged')), 0), 2) AS return_rate_percentage
FROM long_form
GROUP BY dimension, dim_value
ORDER BY dimension, cancel_rate_percentage;