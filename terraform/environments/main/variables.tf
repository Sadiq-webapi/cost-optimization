variable "cur_bucket_name" {
  description = "S3 bucket name for the Cost & Usage Report (must be globally unique)"
  type        = string
}

variable "athena_results_bucket_name" {
  description = "S3 bucket name for Athena query results (must be globally unique)"
  type        = string
}

variable "alert_email" {
  description = "Email to subscribe to cost anomaly alerts"
  type        = string
  default     = ""
}

variable "cleanup_dry_run" {
  description = "If true, the cleanup Lambda only reports findings without deleting resources"
  type        = bool
  default     = true
}

variable "anomaly_lambda_zip_path" {
  description = "Path to the built anomaly-detection Lambda zip"
  type        = string
  default     = "../../../lambda/anomaly-detection/build/anomaly-detection.zip"
}

variable "scheduler_lambda_zip_path" {
  description = "Path to the built scheduler Lambda zip"
  type        = string
  default     = "../../../lambda/scheduler/build/scheduler.zip"
}

variable "cleanup_lambda_zip_path" {
  description = "Path to the built cleanup Lambda zip"
  type        = string
  default     = "../../../lambda/cleanup-unused-resources/build/cleanup.zip"
}
