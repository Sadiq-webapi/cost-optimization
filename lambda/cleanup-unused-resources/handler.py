"""
Unused Resource Cleanup Lambda

Scans the account for common sources of wasted spend and either reports
them (DRY_RUN=true) or deletes them (DRY_RUN=false):
  - Unattached EBS volumes
  - Idle/unassociated Elastic IPs
  - Orphaned EBS snapshots (no source volume)
  - Load balancers with zero registered targets

Environment variables:
  SNS_TOPIC_ARN   topic to publish findings/actions to
  DRY_RUN         "true" (default) to only report, "false" to actually delete
"""

import os
import boto3

SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
DRY_RUN = os.environ.get("DRY_RUN", "true").lower() == "true"

ec2 = boto3.client("ec2")
elbv2 = boto3.client("elbv2")
sns = boto3.client("sns")


def find_unattached_volumes():
    volumes = ec2.describe_volumes(
        Filters=[{"Name": "status", "Values": ["available"]}]
    )["Volumes"]
    return [v["VolumeId"] for v in volumes]


def find_idle_eips():
    addresses = ec2.describe_addresses()["Addresses"]
    return [a["AllocationId"] for a in addresses if "InstanceId" not in a and "AllocationId" in a]


def find_orphaned_snapshots():
    snapshots = ec2.describe_snapshots(OwnerIds=["self"])["Snapshots"]
    valid_volume_ids = {v["VolumeId"] for v in ec2.describe_volumes()["Volumes"]}
    return [
        s["SnapshotId"]
        for s in snapshots
        if s.get("VolumeId") not in valid_volume_ids
    ]


def find_unused_load_balancers():
    unused = []
    for lb in elbv2.describe_load_balancers()["LoadBalancers"]:
        lb_arn = lb["LoadBalancerArn"]
        target_groups = elbv2.describe_target_groups(LoadBalancerArn=lb_arn)["TargetGroups"]
        has_healthy_targets = False
        for tg in target_groups:
            health = elbv2.describe_target_health(TargetGroupArn=tg["TargetGroupArn"])
            if health["TargetHealthDescriptions"]:
                has_healthy_targets = True
                break
        if not has_healthy_targets:
            unused.append(lb["LoadBalancerArn"])
    return unused


def handler(event, context):
    findings = {
        "unattached_volumes": find_unattached_volumes(),
        "idle_eips": find_idle_eips(),
        "orphaned_snapshots": find_orphaned_snapshots(),
        "unused_load_balancers": find_unused_load_balancers(),
    }

    actions_taken = []

    if not DRY_RUN:
        for volume_id in findings["unattached_volumes"]:
            ec2.delete_volume(VolumeId=volume_id)
            actions_taken.append(f"Deleted unattached volume {volume_id}")

        for allocation_id in findings["idle_eips"]:
            ec2.release_address(AllocationId=allocation_id)
            actions_taken.append(f"Released idle EIP {allocation_id}")

        for snapshot_id in findings["orphaned_snapshots"]:
            ec2.delete_snapshot(SnapshotId=snapshot_id)
            actions_taken.append(f"Deleted orphaned snapshot {snapshot_id}")

        # Load balancer deletion is intentionally left manual — false positives
        # here (e.g. blue/green standby LBs) are costlier than the savings.

    total_found = sum(len(v) for v in findings.values())
    if total_found > 0:
        mode = "DRY RUN — no resources deleted" if DRY_RUN else "LIVE — resources deleted"
        message_lines = [f"Unused resource scan ({mode}):", ""]
        for category, ids in findings.items():
            message_lines.append(f"{category}: {len(ids)} found -> {ids}")
        if actions_taken:
            message_lines.append("")
            message_lines.append("Actions taken:")
            message_lines.extend(actions_taken)

        sns.publish(
            TopicArn=SNS_TOPIC_ARN,
            Subject="Unused AWS Resource Report",
            Message="\n".join(message_lines),
        )

    return {"findings": findings, "actions_taken": actions_taken, "dry_run": DRY_RUN}
