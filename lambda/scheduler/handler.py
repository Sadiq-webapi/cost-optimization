"""
Non-Prod Resource Scheduler Lambda

Stops or starts EC2 instances and RDS databases tagged with the schedule
opt-in tag (default key: "auto-schedule", value: "true"), outside business
hours, to eliminate idle non-prod spend.

Triggered by two EventBridge rules (stop / start) each passing
{"action": "stop"} or {"action": "start"} as the event payload.

Environment variables:
  SCHEDULE_TAG_KEY   tag key resources must carry (with value "true") to be
                      managed by this scheduler. Default: "auto-schedule"
"""

import os
import boto3

SCHEDULE_TAG_KEY = os.environ.get("SCHEDULE_TAG_KEY", "auto-schedule")

ec2 = boto3.client("ec2")
rds = boto3.client("rds")


def find_tagged_instances():
    response = ec2.describe_instances(
        Filters=[
            {"Name": f"tag:{SCHEDULE_TAG_KEY}", "Values": ["true"]},
            {"Name": "instance-state-name", "Values": ["running", "stopped"]},
        ]
    )
    instance_ids = []
    for reservation in response["Reservations"]:
        for instance in reservation["Instances"]:
            instance_ids.append(instance["InstanceId"])
    return instance_ids


def find_tagged_db_instances():
    tagged = []
    for db in rds.describe_db_instances()["DBInstances"]:
        tags = rds.list_tags_for_resource(ResourceName=db["DBInstanceArn"])["TagList"]
        tag_map = {t["Key"]: t["Value"] for t in tags}
        if tag_map.get(SCHEDULE_TAG_KEY) == "true":
            tagged.append(db["DBInstanceIdentifier"])
    return tagged


def handler(event, context):
    action = event.get("action")
    if action not in ("stop", "start"):
        raise ValueError(f"Unrecognized action: {action}")

    instance_ids = find_tagged_instances()
    db_ids = find_tagged_db_instances()

    if action == "stop":
        if instance_ids:
            ec2.stop_instances(InstanceIds=instance_ids)
        for db_id in db_ids:
            rds.stop_db_instance(DBInstanceIdentifier=db_id)
    else:
        if instance_ids:
            ec2.start_instances(InstanceIds=instance_ids)
        for db_id in db_ids:
            rds.start_db_instance(DBInstanceIdentifier=db_id)

    return {
        "action": action,
        "ec2_instances_affected": instance_ids,
        "rds_instances_affected": db_ids,
    }
