data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default_public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# --- ECR repositories (already exist; you imported them)
resource "aws_ecr_repository" "app" {
  name         = "clo835-webapp"
  force_delete = true
  image_scanning_configuration {
    scan_on_push = true
  }
  # safety: don’t let TF destroy the repo
  lifecycle { prevent_destroy = true }
}

resource "aws_ecr_repository" "mysql" {
  name         = "clo835-mysql"
  force_delete = true
  image_scanning_configuration {
    scan_on_push = true
  }
  lifecycle { prevent_destroy = true }
}

# --- Security Group (SSH + app ports 8081-8083)
resource "aws_security_group" "lab_sg" {
  name        = "clo835-lab-sg"
  description = "Allow SSH and 8081-8083"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 8081
    to_port     = 8083
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- Amazon Linux 2023 AMI
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["137112412989"] # Amazon
  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

# --- EC2 host with 40-GiB root disk
resource "aws_instance" "lab_ec2" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.small"
  subnet_id                   = data.aws_subnets.default_public.ids[0]
  vpc_security_group_ids      = [aws_security_group.lab_sg.id]
  associate_public_ip_address = true
  key_name                    = var.key_name

  # >>> important: bigger root disk <<<
  root_block_device {
    volume_size = 40
    volume_type = "gp3"
    encrypted   = false
  }

  user_data = <<-EOF
    #!/bin/bash
    dnf -y update
    dnf -y install docker
    systemctl enable --now docker
    usermod -aG docker ec2-user
  EOF

  tags = { Name = "clo835-app-host" }
}

# --- Outputs
output "ecr_app_repo" { value = aws_ecr_repository.app.repository_url }
output "ecr_mysql_repo" { value = aws_ecr_repository.mysql.repository_url }
output "ec2_public_ip" { value = aws_instance.lab_ec2.public_ip }