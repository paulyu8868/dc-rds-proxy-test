# ── Amazon Linux 2023 최신 AMI 자동 조회 ────────────────────────────────

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

# ── SSM 관리용 IAM Role ──────────────────────────────────────────────────

resource "aws_iam_role" "haproxy_ssm" {
  name = "${var.project_name}-haproxy-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.haproxy_ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "haproxy" {
  name = "${var.project_name}-haproxy-profile"
  role = aws_iam_role.haproxy_ssm.name
}

# ── EC2 User Data (HAProxy 자동 설치 + 설정) ─────────────────────────────

locals {
  haproxy_user_data = <<-EOF
    #!/bin/bash
    set -e

    # HAProxy 설치
    dnf install -y haproxy

    # RDS 엔드포인트는 Terraform output으로 확인 후 수동으로 교체하거나
    # 아래 systemd override로 환경변수 주입 가능
    # 현재는 placeholder — terraform apply 후 outputs.tf의 rds_endpoint 값으로 교체
    RDS_ENDPOINT="${aws_db_instance.mysql.address}"
    RDS_PORT=3306

    cat > /etc/haproxy/haproxy.cfg <<HAPROXY_CFG
    global
        log /dev/log local0 info
        maxconn 1000
        user haproxy
        group haproxy
        daemon

    defaults
        log     global
        mode    tcp
        option  tcplog
        option  dontlognull
        timeout connect 10s
        timeout client  60m
        timeout server  60m

    frontend mysql_front
        bind *:3306
        default_backend mysql_back

    backend mysql_back
        mode tcp
        option tcp-check
        server rds1 $${RDS_ENDPOINT}:$${RDS_PORT} check
    HAPROXY_CFG

    systemctl enable haproxy
    systemctl start haproxy

    # 상태 확인 로그
    systemctl status haproxy >> /var/log/haproxy-setup.log 2>&1
  EOF
}

# ── EC2 인스턴스 ─────────────────────────────────────────────────────────

resource "aws_instance" "haproxy" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.haproxy.id]
  iam_instance_profile   = aws_iam_instance_profile.haproxy.name
  key_name               = var.ec2_key_pair_name != "" ? var.ec2_key_pair_name : null

  user_data                   = local.haproxy_user_data
  user_data_replace_on_change = true

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = { Name = "${var.project_name}-haproxy" }
}

# ── Elastic IP ───────────────────────────────────────────────────────────

resource "aws_eip" "haproxy" {
  instance = aws_instance.haproxy.id
  domain   = "vpc"

  # destroy 시 EIP 해제 확인 — 방치 시 시간당 과금
  tags = { Name = "${var.project_name}-haproxy-eip" }
}
