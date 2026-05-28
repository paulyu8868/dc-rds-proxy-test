#!/bin/bash
# 외부 클라이언트에서 HAProxy Proxy 경유 MySQL 연결 테스트
# 실행 위치: 로컬 머신 (mysql client 필요)
set -e

PROXY_IP="${1:?Usage: $0 <proxy-elastic-ip>}"
DB_NAME="test_dc"
DB_USER="admin"

echo "=== [1/3] Proxy EIP TCP 3306 포트 확인 ==="
timeout 5 bash -c "echo > /dev/tcp/${PROXY_IP}/3306" \
  && echo "PASS: TCP 연결 성공" \
  || { echo "FAIL: TCP 연결 실패 — Security Group 또는 HAProxy 상태 확인"; exit 1; }

echo ""
echo "=== [2/3] HAProxy 경유 MySQL 핸드셰이크 확인 ==="
echo "비밀번호 입력 필요:"
echo "  aws secretsmanager get-secret-value --secret-id dc-rds-proxy-test/rds/master-password --query SecretString --output text"
echo ""
mysql -h "$PROXY_IP" -P 3306 -u "$DB_USER" -p "$DB_NAME" \
  -e "SELECT 'PROXY_CONNECTION_OK' AS result, @@hostname AS rds_hostname, VERSION() AS mysql_version;" 2>&1

echo ""
echo "=== [3/3] 간단한 읽기/쓰기 테스트 ==="
mysql -h "$PROXY_IP" -P 3306 -u "$DB_USER" -p "$DB_NAME" <<'SQL'
CREATE TABLE IF NOT EXISTS proxy_test (
  id INT AUTO_INCREMENT PRIMARY KEY,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  note VARCHAR(100)
);
INSERT INTO proxy_test (note) VALUES ('via-proxy-test');
SELECT * FROM proxy_test ORDER BY id DESC LIMIT 5;
SQL

echo ""
echo "=== 완료: Proxy 경유 연결 성공 ==="
