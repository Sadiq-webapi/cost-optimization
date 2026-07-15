-- Cost by service, last 30 days
SELECT
  line_item_product_code AS service,
  SUM(line_item_unblended_cost) AS total_cost
FROM cost_and_usage_report
WHERE line_item_usage_start_date >= date_add('day', -30, current_date)
GROUP BY 1
ORDER BY 2 DESC;
