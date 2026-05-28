# Salesforce DC → RDS MySQL Proxy 연동 검증

Salesforce Data Cloud의 RDS MySQL 커넥터가 자체 Proxy 서버 경유 접속을 지원하는지 검증한 프로젝트.

## 결론

**불가능** — DC URL 형식 제약(`.rds.amazonaws.com` 필수)과 해당 도메인의 DNS 제어권이 AWS에 있어 우회 경로 없음.

## 문서

| 파일 | 설명 |
|------|------|
| [`dc-rds-proxy-test-spec.md`](dc-rds-proxy-test-spec.md) | 검증 설계서 |
| [`phase1-url-validation-results.md`](phase1-url-validation-results.md) | Phase 1: DC URL 형식 검증 결과 |
| [`final-report.md`](final-report.md) | 최종 보고서 (법무팀 제출용) |

## 검증 아키텍처

```
[Salesforce DC] → TCP 3306 → [HAProxy EC2 / Public Subnet]
                                        ↓ TCP passthrough
                              [RDS MySQL / Private Subnet / Public Access OFF]
```

## 인프라 (Terraform)

```
terraform/
├── main.tf              # Provider 설정
├── variables.tf         # 변수 (DC IP, Admin IP 등)
├── network.tf           # VPC, 서브넷, IGW, 라우팅
├── security-groups.tf   # HAProxy SG, RDS SG
├── ec2-proxy.tf         # HAProxy EC2 + EIP + User Data
├── rds.tf               # RDS MySQL + Secrets Manager
└── outputs.tf           # EIP, RDS 엔드포인트 등 출력
```

### 실행 방법

```bash
cd terraform
terraform init
terraform apply
# 검증 완료 후
terraform destroy
```

## 핵심 검증 결과 요약

| 시도 | DNS 조회 | DC 연결 | 결과 |
|------|---------|---------|------|
| 자체 도메인 (`nip.io`) | ✅ 정상 | ❌ Invalid Format | DC가 형식에서 차단 |
| `.rds.amazonaws.com` Route 53 존 생성 | ❌ NXDOMAIN | ⚠️ Could not connect | DNS 제어권 없음 |
| hosts 파일 강제 등록 (로컬) | ✅ 정상 | ✅ DBeaver 연결 성공 | Salesforce 서버에 적용 불가 |
| RDS 직접 접속 (Public OFF) | ✅ 정상 | ❌ 타임아웃 | Private IP 라우팅 불가 |

## 참고

- [Salesforce — Set Up a MySQL Connection](https://developer.salesforce.com/docs/data/data-cloud-int/guide/c360-a-set-up-mysql-connection.html)
- Salesforce Support Case 473557567
- AWS Sandbox 계정: 검증 완료 후 `terraform destroy`로 전체 폐기
