#!/bin/bash
# EC2 Session Manager 또는 Bastion 경유 RDS 직접 연결 테스트
# 실행 위치: HAProxy EC2 내부 (SSM session)
set -e

RDS_ENDPOINT="${1:?Usage: $0 <rds-endpoint>}"
DB_NAME="test_dc"
DB_USER="admin"

echo "=== [1/3] RDS 엔드포인트 DNS 조회 ==="
nslookup "$RDS_ENDPOINT" || host "$RDS_ENDPOINT"

echo ""
echo "=== [2/3] TCP 3306 포트 연결 확인 ==="
timeout 5 bash -c "echo > /dev/tcp/${RDS_ENDPOINT}/3306" \
  && echo "PASS: TCP 연결 성공" \
  || echo "FAIL: TCP 연결 실패"

echo ""
echo "=== [3/3] MySQL 핸드셰이크 확인 ==="
echo "비밀번호 입력 필요 (Secrets Manager에서 조회):"
echo "  aws secretsmanager get-secret-value --secret-id dc-rds-proxy-test/rds/master-password --query SecretString --output text"
echo ""
mysql -h "$RDS_ENDPOINT" -P 3306 -u "$DB_USER" -p "$DB_NAME" \
  -e "SELECT 'DIRECT_CONNECTION_OK' AS result, VERSION() AS mysql_version;" 2>&1

echo ""
echo "=== 완료 ==="
