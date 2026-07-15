variable "aws_account_id" {
  type = string
}

variable "athena_workgroup_name" {
  type = string
}

variable "quicksight_namespace" {
  type    = string
  default = "default"
}

# QuickSight must already be enabled/subscribed in the account (manual, one-time,
# done via the QuickSight console — Terraform cannot create the subscription itself).

resource "aws_quicksight_data_source" "athena_cur" {
  data_source_id = "cur-athena-source"
  name           = "CUR via Athena"
  aws_account_id = var.aws_account_id
  type           = "ATHENA"

  parameters {
    athena {
      work_group = var.athena_workgroup_name
    }
  }

  permission {
    principal = "arn:aws:quicksight:us-east-1:${var.aws_account_id}:user/${var.quicksight_namespace}/admin"
    actions = [
      "quicksight:DescribeDataSource",
      "quicksight:DescribeDataSourcePermissions",
      "quicksight:PassDataSource",
      "quicksight:UpdateDataSource",
      "quicksight:DeleteDataSource",
      "quicksight:UpdateDataSourcePermissions"
    ]
  }
}

output "data_source_arn" {
  value = aws_quicksight_data_source.athena_cur.arn
}
