output "region" {
  value = var.aws_region
}


output "frontend_public_ip" {
  value = aws_instance.frontend.public_ip
}

output "backend_public_ip" {
  value = aws_instance.backend.public_ip
}


output "rds_endpoint" {
  value = aws_db_instance.postgres.endpoint
}

output "backend_url" {
  value = "http://${aws_instance.backend.public_ip}:3000"
}


output "backend_private_ip" {
  value = aws_instance.backend.private_ip
}

output "backend_az" {
  value = aws_instance.backend.availability_zone
}

output "frontend_private_ip" {
  value = aws_instance.frontend.private_ip
}

output "frontend_az" {
  value = aws_instance.frontend.availability_zone
}

output "rds_az" {
  value = aws_db_instance.postgres.availability_zone
}