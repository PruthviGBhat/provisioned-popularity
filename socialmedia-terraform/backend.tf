terraform {
  backend "s3" {
    bucket         = "social-media-tfstate-pruthvi-256603361470-ap-south-1-an"
    key            = "social-media/terraform.tfstate"
    region         = "ap-south-1"
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
    use_lockfile   = true
  }
}