# ── RDS 비밀번호 — AWS Secrets Manager ──────────────────────────────────

resource "random_password" "rds_master" {
  length           = 20
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "aws_secretsmanager_secret" "rds_master" {
  name                    = "${var.project_name}/rds/master-password"
  description             = "RDS MySQL master password for dc-rds-proxy-test"
  recovery_window_in_days = 0 # 검증용 — destroy 즉시 삭제 가능하도록
}

resource "aws_secretsmanager_secret_version" "rds_master" {
  secret_id = aws_secretsmanager_secret.rds_master.id
  secret_string = jsonencode({
    username = var.rds_master_username
    password = random_password.rds_master.result
  })
}

# ── RDS MySQL 8.0 ────────────────────────────────────────────────────────

resource "aws_db_instance" "mysql" {
  identifier        = "${var.project_name}-mysql"
  engine            = "mysql"
  engine_version    = "8.0"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.rds_db_name
  username = var.rds_master_username
  password = random_password.rds_master.result

  db_subnet_group_name   = aws_db_subnet_group.rds.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  # 검증의 핵심: Public Access OFF
  publicly_accessible = false

  # 검증 후 즉시 폐기를 위한 설정
  backup_retention_period = 0
  skip_final_snapshot     = true
  deletion_protection     = false

  # 멀티 AZ 불필요 (검증 전용)
  multi_az = false

  # 마이너 버전 자동 업그레이드 끔 (검증 환경 일관성)
  auto_minor_version_upgrade = false

  tags = { Name = "${var.project_name}-mysql" }
}
