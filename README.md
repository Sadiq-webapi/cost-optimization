# AWS Cloud Cost Optimization Architecture

Continuously monitor AWS spend, automatically identify waste, and apply optimization actions — right-sizing, auto scaling, Spot Instances, storage lifecycle policies — so infrastructure stays cost-efficient without manual audits.

## Architecture

```
Cost Explorer ─▶ Cost & Usage Report (CUR) ─▶ S3 ─▶ Glue Crawler/Catalog
                                                         │
                                                         ▼
                                    Athena (SQL) ─▶ QuickSight (dashboards)
                                          │
                                          ▼
                          Lambda (Cost Anomaly Detection) ─▶ SNS (alerts)
                                          │
                                          ▼
        ┌──────────────────────────────────────────────────────────┐
        │            Optimization Actions (automated + manual)      │
        │  Right-sizing · Auto Scaling · RI/Savings Plans · Spot    │
        │  S3 Lifecycle · Delete Unused Resources · Schedule Non-prod│
        └──────────────────────────────────────────────────────────┘
                                          │
                                          ▼
                        Optimized Infrastructure → feeds back into
                              Step 1 resource inventory (continuous loop)
```

## Repo Structure

```
terraform/
  modules/
    cur-pipeline/       # Cost & Usage Report → S3 bucket + delivery config
    glue-athena/        # Glue Crawler, Data Catalog, Athena workgroup
    anomaly-detection/  # Lambda + SNS wiring for cost anomaly alerts
    quicksight/         # QuickSight data source / dataset pointing at Athena
    s3-lifecycle/        # Reusable S3 lifecycle rule module
    scheduler/            # EventBridge schedules to stop/start non-prod resources
    cleanup/               # EventBridge-triggered Lambda to sweep unused resources
  environments/
    main/               # Root module wiring all of the above together
lambda/
  anomaly-detection/    # Custom cost-spike detection against historical baseline
  cleanup-unused-resources/  # Finds & (optionally) deletes idle EBS/EIPs/snapshots/ELBs
  scheduler/             # Stop/start non-prod EC2 & RDS on a schedule
athena/
  queries/               # Saved SQL: cost by service, cost by tag, month-over-month
docs/
  architecture.md         # KPIs, resource inventory & tagging strategy
  spec.md                 # Original project spec, preserved
.github/workflows/       # CI: terraform fmt/validate, Lambda lint
```

## Prerequisites

- Terraform >= 1.6
- AWS CLI configured with billing/cost-explorer access (management account or a linked account with CUR export permissions)
- QuickSight already enabled in the account (it's a SaaS subscription, not something Terraform provisions from scratch)

## Quick Start

```bash
cd terraform/environments/main
terraform init
terraform apply
```

This provisions:
1. CUR export → dedicated S3 bucket (hourly, resource-level granularity)
2. Glue Crawler + Data Catalog over the CUR data
3. Athena workgroup with saved queries
4. Cost anomaly detection Lambda + SNS topic
5. Scheduler Lambda (stops/starts tagged non-prod resources)
6. Cleanup Lambda (flags/deletes unattached EBS, idle EIPs, orphaned snapshots, unused ELBs)
7. S3 lifecycle policies on the CUR bucket itself (as a working example)

QuickSight dashboards are built manually on top of the Athena tables (Terraform support for QuickSight datasets/analyses is limited — see `terraform/modules/quicksight/README.md`).

## Tagging Requirement

Every resource must carry `environment`, `owner`, and `project` tags — this is what makes cost attribution in Cost Explorer/Athena/QuickSight actually usable. See `docs/architecture.md`.

## KPIs Tracked

- **Lower AWS Bills** — month-over-month spend trend (QuickSight)
- **Better Performance** — latency/throughput unaffected by right-sizing
- **Efficient Resource Usage** — average CPU/memory utilization trending up (less idle capacity)

## Status

- [x] Terraform module skeletons (CUR pipeline, Glue/Athena, anomaly detection, scheduler, cleanup, S3 lifecycle)
- [x] Lambda skeletons (anomaly detection, cleanup, scheduler)
- [x] Saved Athena queries (cost by service, cost by tag, month-over-month)
- [ ] QuickSight dashboard build-out (manual, one-time)
- [ ] Compute Optimizer right-sizing recommendations wired into a review process
- [ ] Reserved Instance / Savings Plan analysis and purchase
- [ ] First full monitor → analyze → optimize loop completed
