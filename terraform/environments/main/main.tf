module "cur_pipeline" {
  source          = "../../modules/cur-pipeline"
  cur_bucket_name = var.cur_bucket_name
}

module "glue_athena" {
  source                      = "../../modules/glue-athena"
  cur_bucket_name             = module.cur_pipeline.cur_bucket_name
  cur_s3_prefix               = module.cur_pipeline.cur_s3_prefix
  athena_results_bucket_name  = var.athena_results_bucket_name
}

module "anomaly_detection" {
  source                     = "../../modules/anomaly-detection"
  lambda_zip_path             = var.anomaly_lambda_zip_path
  database_name                = module.glue_athena.glue_database_name
  athena_workgroup_name        = module.glue_athena.athena_workgroup_name
  athena_results_bucket_arn    = "arn:aws:s3:::${var.athena_results_bucket_name}"
  alert_email                   = var.alert_email
}

module "quicksight" {
  source                  = "../../modules/quicksight"
  aws_account_id           = data.aws_caller_identity.current.account_id
  athena_workgroup_name    = module.glue_athena.athena_workgroup_name
}

module "scheduler" {
  source           = "../../modules/scheduler"
  lambda_zip_path  = var.scheduler_lambda_zip_path
}

module "cleanup" {
  source           = "../../modules/cleanup"
  lambda_zip_path  = var.cleanup_lambda_zip_path
  sns_topic_arn    = module.anomaly_detection.sns_topic_arn
  dry_run          = var.cleanup_dry_run
}

# Example: apply lifecycle policy to the CUR bucket itself
module "cur_bucket_lifecycle" {
  source      = "../../modules/s3-lifecycle"
  bucket_name = module.cur_pipeline.cur_bucket_name
}

output "sns_topic_arn" {
  value = module.anomaly_detection.sns_topic_arn
}

output "glue_database_name" {
  value = module.glue_athena.glue_database_name
}

output "athena_workgroup_name" {
  value = module.glue_athena.athena_workgroup_name
}
