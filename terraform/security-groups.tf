# ── HAProxy EC2 보안 그룹 ────────────────────────────────────────────────

resource "aws_security_group" "haproxy" {
  name        = "${var.project_name}-haproxy-sg"
  description = "HAProxy EC2: DC inbound 3306, RDS outbound 3306"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project_name}-haproxy-sg" }
}

# DC KOR6 아웃바운드 IP에서 3306 인바운드 허용
resource "aws_security_group_rule" "haproxy_in_dc" {
  for_each = toset(var.dc_kor6_outbound_ips)

  security_group_id = aws_security_group.haproxy.id
  type              = "ingress"
  protocol          = "tcp"
  from_port         = 3306
  to_port           = 3306
  cidr_blocks       = [each.value]
  description       = "Salesforce DC KOR6 outbound IP"
}

# 관리용 SSH 인바운드 (Key Pair 사용 시)
resource "aws_security_group_rule" "haproxy_in_ssh" {
  security_group_id = aws_security_group.haproxy.id
  type              = "ingress"
  protocol          = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_blocks       = [var.my_admin_ip]
  description       = "Admin SSH access"
}

# RDS 방향 3306 아웃바운드
resource "aws_security_group_rule" "haproxy_out_rds" {
  security_group_id        = aws_security_group.haproxy.id
  type                     = "egress"
  protocol                 = "tcp"
  from_port                = 3306
  to_port                  = 3306
  source_security_group_id = aws_security_group.rds.id
  description              = "To RDS MySQL"
}

# SSM Session Manager를 위한 HTTPS 아웃바운드
resource "aws_security_group_rule" "haproxy_out_https" {
  security_group_id = aws_security_group.haproxy.id
  type              = "egress"
  protocol          = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "SSM Agent HTTPS outbound"
}

# ── RDS 보안 그룹 ────────────────────────────────────────────────────────

resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "RDS MySQL: allow 3306 from HAProxy SG only"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project_name}-rds-sg" }
}

resource "aws_security_group_rule" "rds_in_haproxy" {
  security_group_id        = aws_security_group.rds.id
  type                     = "ingress"
  protocol                 = "tcp"
  from_port                = 3306
  to_port                  = 3306
  source_security_group_id = aws_security_group.haproxy.id
  description              = "From HAProxy only"
}
