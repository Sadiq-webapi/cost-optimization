"""
Cost Anomaly Detection Lambda

Runs a daily Athena query against the CUR table to compare the last 24h of
spend per service against a trailing 30-day average, and publishes an SNS
alert for any service whose spend deviates beyond ANOMALY_THRESHOLD_PCT.

This complements (not replaces) native AWS Cost Anomaly Detection, which is
also provisioned in terraform/modules/anomaly-detection — this Lambda gives
you a fully custom, queryable baseline against the CUR data directly.

Environment variables:
  GLUE_DATABASE           Glue database name cataloging the CUR table
  ATHENA_WORKGROUP         Athena workgroup to run queries in
  SNS_TOPIC_ARN            topic to publish anomaly alerts to
  ANOMALY_THRESHOLD_PCT    percent deviation from baseline to trigger an alert
  CUR_TABLE_NAME           name of the CUR table in Glue (default: cost_and_usage_report)
"""

import os
import time
import boto3

GLUE_DATABASE = os.environ["GLUE_DATABASE"]
ATHENA_WORKGROUP = os.environ["ATHENA_WORKGROUP"]
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
ANOMALY_THRESHOLD_PCT = float(os.environ.get("ANOMALY_THRESHOLD_PCT", "30"))
CUR_TABLE_NAME = os.environ.get("CUR_TABLE_NAME", "cost_and_usage_report")

athena = boto3.client("athena")
sns = boto3.client("sns")

QUERY = f"""
WITH daily_service_cost AS (
  SELECT
    line_item_product_code AS service,
    date_trunc('day', line_item_usage_start_date) AS usage_day,
    SUM(line_item_unblended_cost) AS daily_cost
  FROM {CUR_TABLE_NAME}
  WHERE line_item_usage_start_date >= date_add('day', -31, current_date)
  GROUP BY 1, 2
),
baseline AS (
  SELECT service, AVG(daily_cost) AS avg_daily_cost
  FROM daily_service_cost
  WHERE usage_day < date_add('day', -1, current_date)
  GROUP BY 1
),
latest AS (
  SELECT service, daily_cost AS latest_cost
  FROM daily_service_cost
  WHERE usage_day = date_add('day', -1, current_date)
)
SELECT
  latest.service,
  baseline.avg_daily_cost,
  latest.latest_cost,
  ((latest.latest_cost - baseline.avg_daily_cost) / NULLIF(baseline.avg_daily_cost, 0)) * 100 AS pct_change
FROM latest
JOIN baseline ON latest.service = baseline.service
WHERE baseline.avg_daily_cost > 0
"""


def run_athena_query(query: str) -> str:
    response = athena.start_query_execution(
        QueryString=query,
        QueryExecutionContext={"Database": GLUE_DATABASE},
        WorkGroup=ATHENA_WORKGROUP,
    )
    query_execution_id = response["QueryExecutionId"]

    while True:
        status = athena.get_query_execution(QueryExecutionId=query_execution_id)
        state = status["QueryExecution"]["Status"]["State"]
        if state in ("SUCCEEDED", "FAILED", "CANCELLED"):
            break
        time.sleep(2)

    if state != "SUCCEEDED":
        reason = status["QueryExecution"]["Status"].get("StateChangeReason", "unknown")
        raise RuntimeError(f"Athena query {state}: {reason}")

    return query_execution_id


def fetch_results(query_execution_id: str):
    paginator = athena.get_paginator("get_query_results")
    rows = []
    for page in paginator.paginate(QueryExecutionId=query_execution_id):
        rows.extend(page["ResultSet"]["Rows"])
    return rows[1:]  # skip header row


def handler(event, context):
    query_execution_id = run_athena_query(QUERY)
    rows = fetch_results(query_execution_id)

    anomalies = []
    for row in rows:
        data = [c.get("VarCharValue") for c in row["Data"]]
        service, avg_cost, latest_cost, pct_change = data
        if pct_change is None:
            continue
        pct_change = float(pct_change)
        if abs(pct_change) >= ANOMALY_THRESHOLD_PCT:
            anomalies.append(
                f"{service}: baseline ${float(avg_cost):.2f}/day -> "
                f"latest ${float(latest_cost):.2f}/day ({pct_change:+.1f}%)"
            )

    if anomalies:
        message = "Cost anomalies detected (>= {}% deviation):\n\n".format(
            ANOMALY_THRESHOLD_PCT
        ) + "\n".join(anomalies)
        sns.publish(
            TopicArn=SNS_TOPIC_ARN,
            Subject="AWS Cost Anomaly Alert",
            Message=message,
        )

    return {"anomalies_found": len(anomalies)}
