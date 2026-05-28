# Salesforce Data Cloud → RDS MySQL Proxy 연동 검증 SPEC

> **작업 대상**: Claude Code
> **목적**: Salesforce Data Cloud(DC)의 RDS MySQL 커넥터가 자체 Proxy 서버를 경유한 RDS 접속을 지원하는지 단계적으로 검증
> **환경**: 별도 sandbox AWS 계정 (운영 환경과 격리)
> **검증 책임자**: 유수종 (밀버스)

---

## 0. 배경 및 가설

### 배경
현재 Anua 프로젝트에서 DC와 AWS RDS MySQL을 직접 연동하는 구조를 채택했으나, 고객사 법무팀(최종원 변호사)이 DB를 Private Zone에 두고 Proxy 서버를 앞단에 두는 방식을 제안. Salesforce Support Case 473557567 답변상으로는 "IP Allowlist + Public Access ON이 유일한 지원 경로"라고 명시되었으나, **공식 문서의 URL 형식 검증을 실제 우회/통과할 수 있는지는 별도 검증이 필요**.

### 검증 가설

**가설 A (URL 검증)**: DC RDS MySQL 커넥터의 Connection URL 입력 필드는 `{section1}.{section2}.{section3}.rds.amazonaws.com[:port]` 형식만 허용하므로, 자체 도메인의 Proxy 호스트명 입력 시 입력 단계에서 차단된다.

**가설 B (실제 연결)**: 만약 가설 A가 어떤 방식으로든 우회된다면, L4 TCP Proxy(HAProxy)를 경유한 MySQL 연결은 프로토콜 측면에서는 동작 가능하다.

### 공식 문서 근거
- [Salesforce Developers — Set Up a MySQL Connection](https://developer.salesforce.com/docs/data/data-cloud-int/guide/c360-a-set-up-mysql-connection.html)
- 인용: *"For AWS RDS MySQL and AWS Aurora MySQL, provide the URL in this format: {section1}.{section2}.{section3}.rds.amazonaws.com[:port]"*

---

## 1. 전체 아키텍처 (Phase 2 기준)

```
┌──────────────────────────┐
│  Salesforce Data Cloud   │
│  (KOR6, ap-northeast-2)  │
│  Outbound IPs (6개)      │
└────────────┬─────────────┘
             │ MySQL Wire Protocol (TCP 3306)
             │ Internet
             ▼
┌──────────────────────────────────────────┐
│  Sandbox AWS Account (ap-northeast-2)    │
│                                          │
│  ┌──────────────────────────────────┐    │
│  │ Public Subnet                    │    │
│  │  ┌────────────────────────────┐  │    │
│  │  │ HAProxy EC2 (t3.micro)     │  │    │
│  │  │ - Elastic IP               │  │    │
│  │  │ - SG: 6 DC IPs / 3306 in   │  │    │
│  │  │ - SG: RDS / 3306 out       │  │    │
│  │  └────────────┬───────────────┘  │    │
│  └───────────────┼──────────────────┘    │
│                  │ TCP passthrough        │
│                  ▼                        │
│  ┌──────────────────────────────────┐    │
│  │ Private Subnet                   │    │
│  │  ┌────────────────────────────┐  │    │
│  │  │ RDS MySQL (db.t3.micro)    │  │    │
│  │  │ - Public Access: OFF       │  │    │
│  │  │ - SG: Proxy SG / 3306 in   │  │    │
│  │  └────────────────────────────┘  │    │
│  └──────────────────────────────────┘    │
└──────────────────────────────────────────┘
```

---

## 2. Phase 1 — URL 입력 검증 (인프라 구축 전 사전 검증)

### 2.1 목적
HAProxy 인프라를 만들기 전에, DC 콘솔이 `.rds.amazonaws.com` 외 도메인을 거부하는지부터 확인. **이 단계에서 차단이 확인되면 Phase 2 진행 여부 재검토**.

### 2.2 테스트 시나리오

| # | 입력 호스트명 | 예상 결과 | 비고 |
|---|---|---|---|
| 1 | `test-proxy.anua.co.kr:3306` | ❌ 거부 | 자체 도메인 |
| 2 | `proxy.example.com:3306` | ❌ 거부 | 일반 도메인 |
| 3 | `ec2-13-125-1-1.compute.amazonaws.com` | ❌ 거부 | AWS EC2 도메인 (RDS 아님) |
| 4 | `myproxy.cluster-xyz.ap-northeast-2.rds.amazonaws.com:3306` | ⚠️ 통과 가능성 있음 | RDS 형식 위장 |
| 5 | `fake.fake.fake.rds.amazonaws.com:3306` | ⚠️ 통과 가능성 있음 | RDS 형식 위장 |
| 6 | (실제 sandbox RDS endpoint) | ✅ 통과 | 정상 케이스 (대조군) |

### 2.3 검증 절차

1. DC 콘솔 → Data Cloud Setup → Connectors → New
2. Source 탭에서 "AWS RDS MySQL" 선택
3. 위 표의 호스트명을 차례로 입력
4. **"Save" 또는 "Test Connection" 버튼 클릭 시점의 에러 메시지를 캡처**
5. 거부 시 에러 메시지를 정확히 기록 (정규식 검증 에러 vs 연결 실패 에러 구분)

### 2.4 산출물

`phase1-url-validation-results.md`:
- 각 테스트 케이스별 입력값, 클릭한 버튼, 받은 에러 메시지, 스크린샷
- 결론: URL 검증 패턴 추정 (클라이언트 사이드 정규식인가, 서버 사이드인가)

### 2.5 의사결정 포인트

- **케이스 1~3 모두 차단**: 가설 A 입증. Phase 2는 "RDS 형식 위장 시도"로 좁혀짐
- **케이스 1~3 중 일부 통과**: Phase 2를 전체 시나리오로 진행
- **케이스 4~5도 차단** (DNS 실제 조회까지 검증): 우회 불가, 검증 종료

---

## 3. Phase 2 — 실제 Proxy 인프라 구축 및 연결 검증

### 3.1 사전 요구사항

- [ ] Sandbox AWS 계정 액세스 (별도 IAM 사용자, MFA)
- [ ] AWS CLI 로컬 설치 및 sandbox profile 설정
- [ ] Salesforce DC 개발/Sandbox 조직 액세스 (시스템 관리자 권한)
- [ ] Phase 1 산출물에서 도출된 우회 가능 시나리오

### 3.2 인프라 구성

#### 3.2.1 네트워크
```
VPC: 10.0.0.0/16
├─ Public Subnet:  10.0.1.0/24 (ap-northeast-2a)
├─ Private Subnet: 10.0.10.0/24 (ap-northeast-2a)
└─ Private Subnet: 10.0.11.0/24 (ap-northeast-2c)  # RDS Subnet Group 위해 2개 AZ
├─ Internet Gateway
└─ Route Tables
    ├─ Public: 0.0.0.0/0 → IGW
    └─ Private: (인터넷 라우트 없음)
```

#### 3.2.2 Security Groups

**HAProxy-SG (Proxy EC2용)**:
- Inbound: TCP 3306, Source = DC KOR6 6개 IP
  ```
  13.110.6.0/24
  13.110.5.0/24
  ... (KOR6 region 공식 IP 6개, AWS RDS 인스턴스 생성 시 확인)
  ```
- Inbound: TCP 22, Source = My IP (관리용 SSH)
- Outbound: TCP 3306, Destination = RDS-SG

**RDS-SG (RDS용)**:
- Inbound: TCP 3306, Source = HAProxy-SG (SG 참조)
- Outbound: 기본값 (Deny all 권장하나 RDS 매니지드 동작 위해 기본 유지)

#### 3.2.3 EC2 (HAProxy)
- AMI: Amazon Linux 2023
- Instance Type: t3.micro
- Subnet: Public Subnet
- Elastic IP 할당
- IAM Role: SSM Agent (관리 편의)
- User Data: HAProxy 자동 설치 + 설정

#### 3.2.4 RDS
- Engine: MySQL 8.0.x
- Instance Class: db.t3.micro
- Subnet Group: Private Subnet 2개
- **Public Accessibility: NO** ← 검증의 핵심
- Initial DB Name: `test_dc`
- Master Username: `admin`
- Master Password: AWS Secrets Manager 생성 + 저장
- Backup: 비활성화 (검증 후 즉시 폐기)
- Deletion Protection: 비활성화

### 3.3 HAProxy 설정

**파일**: `/etc/haproxy/haproxy.cfg`

```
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
    server rds1 <RDS_ENDPOINT>:3306 check
```

**핵심**: L4 TCP 패스스루. MySQL 프로토콜 파싱 일체 없음. TLS는 클라이언트(DC)와 RDS가 직접 핸드셰이크.

### 3.4 IaC 권장사항

Terraform 또는 AWS CDK 사용. 검증 후 `destroy` 한 줄로 정리 가능하도록.

**디렉토리 구조 권장**:
```
dc-rds-proxy-test/
├── terraform/
│   ├── main.tf
│   ├── network.tf
│   ├── ec2-proxy.tf
│   ├── rds.tf
│   ├── security-groups.tf
│   ├── outputs.tf
│   └── variables.tf
├── haproxy/
│   └── haproxy.cfg.tpl
├── scripts/
│   ├── test-direct-rds.sh       # 직접 RDS 연결 (Bastion 경유)
│   ├── test-via-proxy.sh        # Proxy 경유 연결
│   └── prepare-test-data.sh     # 검증용 더미 데이터 적재
└── README.md
```

### 3.5 검증 시나리오

#### 3.5.1 사전 점검 (DC 연동 전)
1. **Direct 연결 가능 여부** (Bastion 또는 Session Manager 경유):
   ```bash
   mysql -h <RDS_ENDPOINT> -u admin -p
   ```
2. **Proxy 경유 연결 가능 여부** (외부 클라이언트에서):
   ```bash
   mysql -h <PROXY_EIP> -u admin -p
   ```
   → 이게 성공해야 DC도 같은 경로로 갈 수 있음

#### 3.5.2 DC 커넥터 등록 시도

Phase 1에서 도출된 우회 시나리오별로:

**시나리오 A — Phase 1에서 RDS 형식 위장 도메인이 통과한 경우**:
1. Route 53에 `proxy.cluster-test.ap-northeast-2.rds.amazonaws.com` 형태의 도메인 등록 시도
   - **주의**: `rds.amazonaws.com`은 AWS 예약 도메인이므로 등록 불가능할 가능성 매우 높음
   - 대안: 우리가 소유한 도메인의 서브도메인을 활용. 예: `proxy.test.cluster-x.ap-northeast-2.rds.amazonaws.com.anua-test.com` (이건 정규식 통과 안 함)
2. DC 커넥터에 해당 호스트명 입력
3. Test Connection 결과 기록

**시나리오 B — Phase 1에서 모두 차단된 경우**:
- 더 이상의 우회 시도 불필요
- 검증 종료, 결과 문서화

#### 3.5.3 연결 성공 시 추가 검증
- 실제 Data Stream 생성 가능 여부
- DLO에 데이터 적재 확인
- HAProxy 로그에서 DC 트래픽 식별

### 3.6 산출물

`phase2-proxy-connection-results.md`:
- HAProxy/RDS 인프라 구축 로그
- Direct vs Proxy 경유 mysql 클라이언트 연결 결과
- DC 커넥터 등록 시도 결과 (시나리오별)
- 결론: Proxy 우회 가능 여부 최종 판정

---

## 4. 작업 지침 (Claude Code용)

### 4.1 진행 순서
1. **Phase 1 먼저, 인프라 구축 전**. 사용자가 직접 DC 콘솔에서 시도하는 작업이므로 Claude Code는 결과 기록 템플릿만 준비.
2. Phase 1 결과에 따라 Phase 2 범위가 결정되므로, **Phase 1 종료 후 사용자 컨펌 후 Phase 2 진행**.
3. Phase 2는 Terraform IaC 우선. 수동 콘솔 작업 최소화.

### 4.2 코드/설정 작성 시 원칙
- **최소 diff**: 기존 코드가 있다면 필요한 부분만 수정
- **변수화**: 하드코딩된 IP, ARN, 엔드포인트는 모두 `variables.tf` 또는 `.env`로 분리
- **주석**: 비표준 설정이나 검증 목적 관련 설정에는 한국어 주석 첨부
- **민감 정보 차단**: 비밀번호, 액세스 키 등은 절대 코드에 하드코딩 금지. Secrets Manager 또는 AWS Systems Manager Parameter Store 사용

### 4.3 검증 기록 형식
PR 분석 워크플로우와 동일한 톤으로:
```
| 검증일자 | Phase | 시나리오 | 입력값 | 결과 | 에러 메시지 | 비고 |
```

### 4.4 정리(Cleanup)
- 검증 종료 시 `terraform destroy` 가능하도록
- RDS 백업 자동 생성 비활성화 (불필요한 비용 방지)
- Elastic IP 해제 확인 (방치 시 시간당 과금)

---

## 5. 비용 예상 (검증 1주 기준)

| 리소스 | 단가 | 7일 비용 |
|---|---|---|
| EC2 t3.micro (Proxy) | $0.0104/h | ~$1.75 |
| Elastic IP (사용 중) | 무료 | $0 |
| RDS db.t3.micro | $0.020/h | ~$3.36 |
| EBS 20GB | $0.114/GB/month | ~$0.50 |
| 데이터 전송 (소량) | - | ~$1.00 |
| **합계** | | **약 $7 (₩10,000 미만)** |

---

## 6. 위험 및 주의사항

### 6.1 Sandbox 격리
- 운영 환경의 IAM/네트워크와 절대 공유 금지
- Sandbox AWS 계정은 검증 종료 후 즉시 리소스 폐기

### 6.2 Salesforce 계정
- 운영 Salesforce 조직 사용 금지. Developer Edition 또는 별도 Sandbox 조직 사용
- 검증 후 생성된 Connector/Data Stream은 삭제

### 6.3 데이터
- 실제 Anua 데이터 사용 금지. 더미 데이터만 사용

### 6.4 Phase 1에서 차단 확인 시
- Phase 2 진행은 시간/비용 낭비. 즉시 종료하고 결과 문서화로 마무리

---

## 7. 최종 산출물 종합

검증 완료 시 다음을 정리:

1. **`final-report.md`** (법무팀 회신용)
   - Phase 1 / Phase 2 결과 요약
   - "공식 문서 + 실제 검증" 양 측 근거로 Proxy 방식 불가능함을 입증
   - 또는 (예상 외) 가능하다면, 보안 강화안 함께 제시

2. **`terraform/` (검증 인프라 IaC)** — 향후 재현/감사용 보관

3. **`evidence/` (스크린샷, 로그)** — 보안팀 제출용 증거 자료

---

## 부록 A — DC KOR6 Outbound IP 목록

Salesforce 공식 페이지에서 최신 IP 확인 필수:
- [Salesforce Data Cloud IP Address Allowlist](https://help.salesforce.com/s/articleView?id=data.c360_a_data_cloud_ip_address_allowlist.htm)
- Phase 1 시작 전 최신 IP 목록 확인 후 Terraform 변수로 등록

## 부록 B — 참고 문서

- [Salesforce — Set Up a MySQL Connection (Beta)](https://developer.salesforce.com/docs/data/data-cloud-int/guide/c360-a-set-up-mysql-connection.html)
- [AWS RDS — Security Best Practices](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_BestPractices.Security.html)
- [HAProxy — MySQL TCP Mode](https://www.haproxy.com/documentation/haproxy-configuration-tutorials/load-balancing/tcp/)
- Salesforce Support Case 473557567 (내부 참조)
