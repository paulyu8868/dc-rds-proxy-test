# 최종 검증 보고서: Salesforce DC → RDS Proxy 우회 가능성 검증

> **작성일**: 2026-05-28  
> **작성자**: 유수종 (밀버스)  
> **목적**: 법무팀 제안(Proxy 서버 경유 RDS 연동) 기술적 실현 가능성 검증  
> **결론**: **불가능** — DC URL 형식 제약과 DNS 도메인 소유권 문제로 우회 경로 없음

---

## 1. 배경

고객사 법무팀이 RDS를 Private Zone에 두고 Proxy 서버를 앞단에 배치하는 구조를 제안했으나, Salesforce DC RDS MySQL 커넥터의 URL 입력 형식 제약으로 인해 실현 가능성 검증이 필요했음.

**Salesforce 공식 문서 명시 형식**:
```
{section1}.{section2}.{section3}.rds.amazonaws.com[:port]
```

---

## 2. Phase 1 — URL 형식 검증 결과

### 테스트 환경
- Salesforce DC 조직: CAN 리전
- 테스트 일자: 2026-05-28

### 결과 요약

| # | 입력 호스트명 | 결과 | 에러 메시지 |
|---|---|---|---|
| 1 | `test-proxy.anua.co.kr:3306` | ❌ 입력 단계 거부 | `Invalid Format` |
| 2 | `proxy.example.com:3306` | ❌ 입력 단계 거부 | `Invalid Format` |
| 3 | `ec2-13-125-1-1.compute.amazonaws.com:3306` | ❌ 입력 단계 거부 | `Invalid Format` |
| 4 | `myproxy.cluster-xyz.ap-northeast-2.rds.amazonaws.com:3306` | ⚠️ 형식 통과 | `Could not connect to url provided` |
| 5 | `fake.fake.fake.rds.amazonaws.com:3306` | ⚠️ 형식 통과 | `Could not connect to url provided` |

### 핵심 발견
- DC는 **클라이언트 사이드 정규식**으로 `.rds.amazonaws.com` 접미사만 허용
- 형식 통과 시 DC 서버가 해당 호스트명으로 **실제 TCP 연결 시도**
- 에러 구분: `Invalid Format`(형식 거부) vs `Could not connect`(연결 시도 후 실패)

---

## 3. Phase 2 — Proxy 인프라 구축 및 DNS 우회 시도

### 3.1 구축 인프라 (AWS ap-northeast-2 Sandbox)

| 리소스 | 상세 |
|--------|------|
| HAProxy EC2 | t3.micro, Public Subnet, EIP: `54.116.178.227` |
| RDS MySQL | db.t3.micro, Private Subnet, **Public Access OFF** |
| RDS 엔드포인트 | `dc-rds-proxy-test-mysql.cxi2y4oio4is.ap-northeast-2.rds.amazonaws.com` |

### 3.2 Proxy 정상 동작 확인 ✅

| 테스트 방법 | 접속 호스트 | 결과 |
|-------------|------------|------|
| DBeaver (IP) | `54.116.178.227:3306` | ✅ MySQL 8.0 연결 성공 |
| DBeaver (nip.io DNS) | `proxy.54.116.178.227.nip.io:3306` | ✅ 연결 성공 |
| DBeaver (hosts 파일 등록) | `myproxy.cluster-test.ap-northeast-2.rds.amazonaws.com:3306` | ✅ 연결 성공 |
| RDS 직접 접속 (Public OFF) | `dc-rds-proxy-test-mysql...rds.amazonaws.com:3306` | ❌ 타임아웃 (Private) |

> **Proxy 기술 자체는 완벽히 동작함.** HAProxy L4 TCP 패스스루로 Private RDS에 정상 연결 확인.

### 3.3 DNS 우회 시도 및 실패 원인

#### 시도 1 — Route 53에서 `.rds.amazonaws.com` 존 생성
- **생성**: Route 53이 `ap-northeast-2.rds.amazonaws.com` 호스티드 존 생성 허용 ✅
- **A 레코드 추가**: `myproxy.cluster-test.ap-northeast-2.rds.amazonaws.com` → `54.116.178.227` ✅
- **DNS 조회**: ❌ `NXDOMAIN` (공개 인터넷에서 조회 불가)

```
실패 원인:
rds.amazonaws.com의 DNS 권한은 Amazon 소유 NS 서버가 관리
 → ns-527.awsdns-01.net (Amazon)
 → ns-1978.awsdns-55.co.uk (Amazon)

Route 53 고객 존은 상위 도메인에서 위임(delegation)이 없으므로
공개 DNS에서 아무도 참조하지 않음
```

#### 시도 2 — 자체 도메인(nip.io) DNS
- DNS 조회: ✅ 정상 응답 (`54.116.178.227`)
- DBeaver 연결: ✅ 성공
- **DC 콘솔 입력**: ❌ `Invalid Format` (`.rds.amazonaws.com` 형식 아님)

#### 시도 3 — hosts 파일 강제 등록 (로컬 한정)
- 로컬 DNS 해석: ✅ `myproxy.cluster-test.ap-northeast-2.rds.amazonaws.com` → `54.116.178.227`
- DBeaver 연결: ✅ 성공
- **Salesforce DC 서버 적용 가능 여부**: ❌ 불가 (Salesforce 인프라 접근 권한 없음)

---

## 4. 최종 결론

### 불가능 판정 근거

```
[경로 A] 자체 도메인 사용
  자체 DNS → DC URL 형식 검증에서 차단 (Invalid Format)

[경로 B] .rds.amazonaws.com 형식 DNS 생성
  Route 53 존 생성은 가능하나 → 공개 DNS 조회 불가 (NXDOMAIN)
  이유: rds.amazonaws.com 도메인 소유권이 Amazon에 있어
        하위 도메인을 고객이 제어할 수 없음

[경로 C] hosts 파일 조작
  로컬에서는 가능하나 → Salesforce DC 서버에는 적용 불가
```

**어떤 경로로도 DC가 Proxy를 통해 Private RDS에 연결하는 것은 불가능.**

### 권장 대안

| 방안 | 설명 | 비고 |
|------|------|------|
| **현재 지원 경로 수용** | RDS Public Access ON + DC IP Allowlist | Salesforce 공식 지원 방식 |
| **Salesforce Private Connect** | PrivateLink 기반 전용 연결 | Enterprise 계약 필요, 지원 여부 확인 필요 |
| **중간 API 레이어** | Public API(Lambda) → Private RDS | RDS 완전 Private 유지 가능 |

---

## 5. 증거 자료 목록

| 파일 | 내용 |
|------|------|
| `evidence/tc1-invalid-format.png` | 자체 도메인 입력 시 Invalid Format |
| `evidence/tc4-could-not-connect.png` | RDS 형식 도메인 Test Connection 실패 |
| `evidence/route53-zone-created.png` | Route 53 존 생성 성공 화면 |
| `evidence/nslookup-nxdomain.png` | 공개 DNS 조회 실패 (NXDOMAIN) |
| `evidence/dbeaver-proxy-ip.png` | DBeaver + Proxy IP 연결 성공 |
| `evidence/dbeaver-nip-dns.png` | DBeaver + nip.io DNS 연결 성공 |
| `evidence/dbeaver-rds-format-dns.png` | DBeaver + RDS 형식 DNS 연결 성공 (hosts 파일) |
| `evidence/dc-nipio-invalid-format.png` | DC에서 nip.io 입력 시 Invalid Format |

---

*Salesforce Support Case 473557567 참조*  
*검증 인프라: AWS ap-northeast-2 Sandbox 계정 (905418322252), 검증 완료 후 폐기*
