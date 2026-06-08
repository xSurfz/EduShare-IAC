variable "aws_region" {
  default = "us-east-1"
}

variable "my_ip" {
  description = "IP publica para SSH"
  type        = string
}


variable "key_name" {
  type = string
}

variable "db_name" {
  default = "edushare"
}

variable "db_user" {
  default = "postgres"
}

variable "db_password" {
  sensitive = true
}