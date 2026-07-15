# Architecture Notes

## Resource Inventory Scope

| Category  | Resources |
|-----------|-----------|
| Compute   | EC2 instances, ECS services, Lambda functions, Auto Scaling groups |
| Storage   | S3 buckets, EBS volumes, EFS file systems |
| Database  | RDS instances, DynamoDB tables |
| Network   | VPCs, ELBs/ALBs, NAT Gateways |
| Other     | CloudWatch, SQS queues, API Gateway |

## Tagging Strategy

Every resource in every category above must carry, at minimum:

- `environment` — e.g. `prod`, `staging`, `dev`
- `owner` — team or individual responsible
- `project` — cost-attribution grouping

These become **activated cost allocation tags** in Billing settings so they
appear as `resource_tags_user_*` columns in the CUR and are queryable in
Athena / visualizable in QuickSight (see `athena/queries/cost_by_tag.sql`).

Resources opted into the automated non-prod scheduler additionally carry
`auto-schedule: true` (see `terraform/modules/scheduler`).

## Optimization Actions Reference

| Action | Mechanism | Where |
|---|---|---|
| Right-sizing | Cost Explorer / Compute Optimizer recommendations, applied manually or via a review process | Manual + `docs/runbook.md` |
| Auto Scaling | ASG / ECS scaling policies matching real-time demand | `terraform/environments/*` (app-tier modules in the DR/primary repos, or your service's own ASG config) |
| Reserved Instances / Savings Plans | Analyze steady-state usage via Cost Explorer, purchase 1- or 3-year commitments | Manual (Billing console) |
| Spot Instances | Migrate fault-tolerant/stateless/batch workloads | Per-workload ASG / ECS capacity provider config |
| S3 Lifecycle Policies | Transition to IA/Glacier, expire old data | `terraform/modules/s3-lifecycle` |
| Delete Unused Resources | Detect & clean unattached EBS, idle EIPs, orphaned snapshots, unused ELBs | `terraform/modules/cleanup`, `lambda/cleanup-unused-resources` |
| Schedule Non-prod Resources | Stop/start dev/test/staging outside business hours | `terraform/modules/scheduler`, `lambda/scheduler` |

## The Continuous Loop

```
Step 1: Inventory & tag resources
   → Step 2: Monitor (CUR → S3 → Glue)
      → Step 3: Analyze (Athena → QuickSight → Anomaly Lambda → SNS)
         → Step 4: Optimize (right-size, scale, RI/Spot, lifecycle, cleanup, schedule)
            → Step 5: Optimized infra feeds back into Step 1
               → repeat continuously
```

This is intentionally a loop, not a one-time project — Step 5 explicitly
routes optimized infrastructure back into the Step 1 inventory so
monitor → analyze → optimize keeps running.

## KPIs (tracked in QuickSight, see Step 6)

- **Lower AWS Bills** — primary KPI, month-over-month total spend
- **Better Performance** — latency/throughput unaffected post-right-sizing
- **Efficient Resource Usage** — average CPU/memory utilization trending toward target range (proves waste elimination, not just cost-shifting)
