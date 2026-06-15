locals {
  rg_name        = "rg-${var.opentreid}-deploy"
  sa_name        = "st${var.opentreid}deploy"
  container_name = "tfstate"
  tfstate_key    = "bootstrap.tfstate"
}
