output "proxy_elastic_ip" {
  description = "HAProxy EC2 Elastic IP — DC 커넥터에 입력할 Proxy 호스트"
  value       = aws_eip.haproxy.public_ip
}

output "proxy_instance_id" {
  description = "HAProxy EC2 Instance ID (SSM Session Manager 접속용)"
  value       = aws_instance.haproxy.id
}

output "rds_endpoint" {
  description = "RDS MySQL 엔드포인트 (내부 전용 — HAProxy 설정에서 사용)"
  value       = aws_db_instance.mysql.address
}

output "rds_port" {
  description = "RDS MySQL 포트"
  value       = aws_db_instance.mysql.port
}

output "rds_db_name" {
  description = "초기 DB명"
  value       = aws_db_instance.mysql.db_name
}

output "rds_master_secret_arn" {
  description = "Secrets Manager ARN — 비밀번호 조회: aws secretsmanager get-secret-value --secret-id <ARN>"
  value       = aws_secretsmanager_secret.rds_master.arn
}

output "ssm_session_command" {
  description = "SSM으로 HAProxy EC2 접속하는 명령어"
  value       = "aws ssm start-session --target ${aws_instance.haproxy.id} --region ${var.aws_region}"
}

output "mysql_via_proxy_command" {
  description = "Proxy 경유 MySQL 접속 테스트 명령어"
  value       = "mysql -h ${aws_eip.haproxy.public_ip} -P 3306 -u ${var.rds_master_username} -p ${var.rds_db_name}"
}
