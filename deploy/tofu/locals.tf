data "http" "my_ip" {
  url = "https://ipecho.net/plain"
}

locals {
  my_ip = chomp(data.http.my_ip.response_body)
}