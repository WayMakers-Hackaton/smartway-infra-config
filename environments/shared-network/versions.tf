terraform {

  required_version = "= 1.17.1"
  required_providers {

    aws = { source = "hashicorp/aws", version = "= 6.25.0"

    }


  }
}
terraform {
  backend "s3" {}
}
