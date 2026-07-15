-- Top 10 most expensive resources by resource ID, last 30 days
-- Useful for spotting right-sizing candidates alongside Compute Optimizer.
SELECT
  line_item_resource_id AS resource_id,
  line_item_product_code AS service,
  SUM(line_item_unblended_cost) AS total_cost
FROM cost_and_usage_report
WHERE line_item_usage_start_date >= date_add('day', -30, current_date)
  AND line_item_resource_id != ''
GROUP BY 1, 2
ORDER BY 3 DESC
LIMIT 10;
