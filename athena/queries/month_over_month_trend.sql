-- Month-over-month spend trend, last 6 months
SELECT
  date_trunc('month', line_item_usage_start_date) AS month,
  SUM(line_item_unblended_cost) AS total_cost
FROM cost_and_usage_report
WHERE line_item_usage_start_date >= date_add('month', -6, current_date)
GROUP BY 1
ORDER BY 1;
