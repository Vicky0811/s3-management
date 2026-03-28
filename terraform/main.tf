# ─────────────────────────────────────────────────────────────────────────────
# S3 File Manager — AWS Resources only
# Creates: S3 bucket, Ubuntu EC2, IAM role, security group, key pair
# You will SSH in manually and set everything up yourself.
# ─────────────────────────────────────────────────────────────────────────────

provider "aws" {
  profile = "arovm"
  region = var.aws_region
}

# Use the default VPC — no custom networking needed for learning
data "aws_vpc" "default" {
  default = true
}

# ─────────────────────────────────────────────────────────────────────────────
# S3 Bucket
# ─────────────────────────────────────────────────────────────────────────────
resource "aws_s3_bucket" "files" {
  bucket        = "vicky-s3-2026"
  force_destroy = true # lets `terraform destroy` empty and delete the bucket

  tags = {
    Name    = "vicky-s3-2026"
    Project = "s3-file-manager"
  }
}

# Block all public access
resource "aws_s3_bucket_public_access_block" "files" {
  bucket                  = aws_s3_bucket.files.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ─────────────────────────────────────────────────────────────────────────────
# IAM Role — lets EC2 talk to S3 without any hardcoded credentials
# ─────────────────────────────────────────────────────────────────────────────
resource "aws_iam_role" "ec2_s3" {
  name = "s3-file-manager-ec2-role"

  # Trust policy: only EC2 instances can assume this role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Permission policy: what EC2 is allowed to do on S3
resource "aws_iam_role_policy" "s3_access" {
  name = "s3-file-manager-policy"
  role = aws_iam_role.ec2_s3.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # List the bucket contents
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
        Resource = aws_s3_bucket.files.arn
      },
      {
        # Read, upload, delete individual objects
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.files.arn}/*"
      }
    ]
  })
}

# Instance profile is the "container" that attaches a role to an EC2 instance
resource "aws_iam_instance_profile" "ec2" {
  name = "s3-file-manager-instance-profile"
  role = aws_iam_role.ec2_s3.name
}

# ─────────────────────────────────────────────────────────────────────────────
# Security Group
# ─────────────────────────────────────────────────────────────────────────────
resource "aws_security_group" "app" {
  name        = "s3-file-manager-sg"
  description = "SSH + app port"
  vpc_id      = data.aws_vpc.default.id

  # SSH — tighten to your IP in production: "YOUR_IP/32"
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # The app (Nginx reverse proxy) will listen here
  ingress {
    description = "App"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # All outbound allowed (needed for apt-get, docker pull, etc.)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ──────────────────────────────────────────────────────────────────────────────────────────
# EC2 Instance — Ubuntu 24.04, no bootstrap script :
# ──────────────────────────────────────────────────────────────────────────────────────────
resource "aws_instance" "app" {
  ami                    = "ami-0b6c6ebed2801a5cb"
  instance_type          = "t3.micro"
  key_name               = "project-arovm"
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2.name

  root_block_device {
    volume_size           = 30   # GB
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # No user_data — you'll SSH in and set things up manually

  tags = {
    Name    = "s3-file-manager-server"
    Project = "s3-file-manager"
  }
}
