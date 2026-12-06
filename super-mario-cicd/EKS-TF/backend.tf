terraform {
  backend "s3" {
    bucket = "mario-tfstate-awsbuc" # <-- put YOUR S3 bucket name (created in ap-southeast-1)
    key    = "EKS/terraform.tfstate"
    region = "ap-southeast-1"
    # no "profile": GitHub Actions passes AWS credentials through secrets
  }
}
