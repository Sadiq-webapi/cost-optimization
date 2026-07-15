-- Cost by tag (owner / project / environment), last 30 days
-- Requires the CUR to be enabled with "Resource IDs" + activated cost allocation tags.
SELECT
  resource_tags_user_owner AS owner,
  resource_tags_user_project AS project,
  resource_tags_user_environment AS environment,
  SUM(line_item_unblended_cost) AS total_cost
FROM cost_and_usage_report
WHERE line_item_usage_start_date >= date_add('day', -30, current_date)
GROUP BY 1, 2, 3
ORDER BY 4 DESC;
