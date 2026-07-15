terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "<your-tfstate-bucket>"
    key            = "cost-optimization/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}

provider "aws" {
  region = "us-east-1" # CUR + Cost Explorer APIs are us-east-1 only
}

data "aws_caller_identity" "current" {}
