# Only copy to backend.tf AFTER the bucket exists; then init -migrate-state.
terraform {
  backend "s3" {}
}
