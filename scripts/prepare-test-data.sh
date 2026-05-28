#!/bin/bash
# DC Data Stream 검증용 더미 데이터 적재
# 실행 위치: 로컬 머신 또는 EC2 내부
set -e

HOST="${1:?Usage: $0 <host> (proxy-ip or rds-endpoint)}"
DB_NAME="test_dc"
DB_USER="admin"

echo "=== DC 연동 검증용 더미 데이터 생성 ==="
echo "Host: $HOST"
echo ""

mysql -h "$HOST" -P 3306 -u "$DB_USER" -p "$DB_NAME" <<'SQL'
-- 기존 테스트 테이블 정리
DROP TABLE IF EXISTS dc_test_contacts;
DROP TABLE IF EXISTS dc_test_orders;

-- 연락처 테이블 (DC Contact Point 매핑용)
CREATE TABLE dc_test_contacts (
  id          VARCHAR(36) PRIMARY KEY,
  email       VARCHAR(255) NOT NULL,
  first_name  VARCHAR(100),
  last_name   VARCHAR(100),
  phone       VARCHAR(50),
  created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

INSERT INTO dc_test_contacts (id, email, first_name, last_name, phone) VALUES
  ('c001', 'test1@anua-test.com', '테스트', '유저1', '010-0000-0001'),
  ('c002', 'test2@anua-test.com', '테스트', '유저2', '010-0000-0002'),
  ('c003', 'test3@anua-test.com', '테스트', '유저3', '010-0000-0003');

-- 주문 테이블 (DC 이벤트 매핑용)
CREATE TABLE dc_test_orders (
  order_id    VARCHAR(36) PRIMARY KEY,
  contact_id  VARCHAR(36) NOT NULL,
  amount      DECIMAL(10,2),
  status      VARCHAR(50),
  ordered_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO dc_test_orders (order_id, contact_id, amount, status) VALUES
  ('o001', 'c001', 99000.00, 'completed'),
  ('o002', 'c001', 45000.00, 'completed'),
  ('o003', 'c002', 129000.00, 'pending');

SELECT 'contacts' AS table_name, COUNT(*) AS row_count FROM dc_test_contacts
UNION ALL
SELECT 'orders', COUNT(*) FROM dc_test_orders;
SQL

echo ""
echo "=== 더미 데이터 적재 완료 ==="
