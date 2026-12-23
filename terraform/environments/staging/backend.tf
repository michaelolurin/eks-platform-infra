terraform {
  backend "s3" {
    bucket         = "olurin-eks-platform-tfstate"
    key            = "staging/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "olurin-eks-platform-tflock"
    encrypt        = true
  }
}
