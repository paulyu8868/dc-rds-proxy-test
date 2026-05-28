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
    # L4 TCP 패스스루 — MySQL 프로토콜 파싱 없음
    # TLS는 DC와 RDS가 직접 핸드셰이크 (HAProxy는 암호화 내용 불개입)
    option tcp-check
    server rds1 ${RDS_ENDPOINT}:3306 check
