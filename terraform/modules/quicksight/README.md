# QuickSight Module

Terraform provisions the **Athena data source** only. QuickSight datasets,
analyses, and dashboards are built manually in the console on top of that
data source, because:

- QuickSight must be manually subscribed/enabled in the account first (SaaS
  subscription — not a Terraform-manageable resource).
- Dataset/analysis/dashboard definitions in `aws_quicksight_*` resources are
  verbose and brittle to hand-author; it's more practical to build the first
  dashboard in the console, then optionally export it as a Terraform-managed
  template later via `aws_quicksight_template`.

**Manual steps after `terraform apply`:**
1. In the QuickSight console, create a new dataset from the `CUR via Athena`
   data source (created by this module), pointing at the Glue-cataloged CUR
   table.
2. Build an analysis with: spend by service (time series), spend by tag
   (owner/project/environment), month-over-month trend, top 10 cost drivers.
3. Publish as a dashboard and share with finance/DevOps stakeholders.
