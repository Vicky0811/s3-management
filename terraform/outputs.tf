output "ec2_public_ip" {
  value = aws_instance.app.public_ip
}

output "ssh_command" {
  value = "ssh -i ~/.ssh/id_rsa ubuntu@${aws_instance.app.public_ip}"
}

output "app_url" {
  value = "http://${aws_instance.app.public_ip}:8080"
}

output "s3_bucket_name" {
  value = aws_s3_bucket.files.bucket
}

output "ami_used" {
  description = "Ubuntu AMI that was selected"
  value       = data.aws_ami.ubuntu.id
}
