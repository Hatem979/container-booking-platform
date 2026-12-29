terraform {
  backend "s3" {
    bucket       = "container-booking-tfstate-hatem99"
    key          = "environments/dev/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}