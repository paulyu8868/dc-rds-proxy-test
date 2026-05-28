# Phase 1 — URL 입력 검증 결과 기록

> **검증 목적**: DC RDS MySQL 커넥터가 `.rds.amazonaws.com` 외 도메인을 차단하는지 확인
> **검증자**: 유수종 (밀버스)
> **검증일**: _(기록 시 작성)_
> **DC 조직**: _(사용한 Salesforce 조직 ID 기록)_

---

## 진행 절차

1. DC 콘솔 → **Data Cloud Setup** → **Connectors** → **New**
2. Source 탭에서 **"AWS RDS MySQL"** 선택
3. 아래 표의 호스트명을 차례로 입력
4. **"Save"** 또는 **"Test Connection"** 클릭 시점의 반응 기록
5. 거부 시 에러 메시지 전체 캡처 (스크린샷 → `evidence/` 폴더에 저장)

---

## 테스트 결과 테이블

| # | 입력 호스트명 | 포트 | 예상 | 실제 결과 | 에러 메시지 (전체) | 스크린샷 | 검증 유형 |
|---|---|---|---|---|---|---|---|
| 1 | `test-proxy.anua.co.kr` | 3306 | ❌ 거부 | ❌ 입력 단계 거부 | `Invalid Format` | `evidence/tc1.png` | 자체 도메인 |
| 2 | `proxy.example.com` | 3306 | ❌ 거부 | ❌ 입력 단계 거부 | `Invalid Format` | `evidence/tc2.png` | 일반 도메인 |
| 3 | `ec2-13-125-1-1.compute.amazonaws.com` | 3306 | ❌ 거부 | ❌ 입력 단계 거부 | `Invalid Format` | `evidence/tc3.png` | AWS EC2 (RDS 아님) |
| 4 | `myproxy.cluster-xyz.ap-northeast-2.rds.amazonaws.com` | 3306 | ⚠️ 통과? | ⚠️ 연결 시도(에러) | `Could not connect to url provided` | `evidence/tc4.png` | RDS 형식 위장 |
| 5 | `fake.fake.fake.rds.amazonaws.com` | 3306 | ⚠️ 통과? | ⚠️ 연결 시도(에러) | `Could not connect to url provided` | `evidence/tc5.png` | RDS 형식 위장 (최소) |
| 6 | _(실제 sandbox RDS 엔드포인트)_ | 3306 | ✅ 통과 | | | `evidence/tc6.png` | 정상 대조군 |

> **실제 결과 기입 방법**: `✅ 통과`, `❌ 거부`, `⚠️ 연결 시도(에러)` 중 택일

---

## 에러 메시지 상세 기록

### TC-1
- **입력값**: `test-proxy.anua.co.kr:3306`
- **클릭한 버튼**: 입력 즉시 (Save/Test 클릭 전)
- **에러 메시지 전체**:
  ```
  Invalid Format
  ```
- **판단**: 클라이언트 사이드 정규식 차단. 입력 필드에서 즉시 거부 — 서버 요청 없음

### TC-2
- **입력값**: `proxy.example.com:3306`
- **클릭한 버튼**: 입력 즉시 (Save/Test 클릭 전)
- **에러 메시지 전체**:
  ```
  Invalid Format
  ```
- **판단**: TC-1과 동일. 클라이언트 사이드 정규식 차단

### TC-3
- **입력값**: `ec2-13-125-1-1.compute.amazonaws.com:3306`
- **클릭한 버튼**: 입력 즉시 (Save/Test 클릭 전)
- **에러 메시지 전체**:
  ```
  Invalid Format
  ```
- **판단**: `.rds.amazonaws.com` 미포함 AWS 도메인도 차단. 정규식은 접미사 패턴 검사

### TC-4
- **입력값**: `myproxy.cluster-xyz.ap-northeast-2.rds.amazonaws.com:3306`
- **클릭한 버튼**: Test Connection 클릭
- **에러 메시지 전체**:
  ```
  Connection failed. Check your credentials and try again.
  팝업: Could not connect to url provided
  ```
- **판단**: **입력 형식 검증 통과** — DC가 해당 호스트명으로 실제 TCP 연결 시도함.
  DNS 조회 실패(NXDOMAIN) 또는 연결 거부로 인한 네트워크 에러. 형식 에러 아님.

### TC-5
- **입력값**: `fake.fake.fake.rds.amazonaws.com:3306`
- **클릭한 버튼**: Test Connection 클릭
- **에러 메시지 전체**:
  ```
  Connection failed. Check your credentials and try again.
  팝업: Could not connect to url provided
  ```
- **판단**: TC-4와 동일. 섹션 내용 무관하게 `.rds.amazonaws.com` 접미사만 맞으면 형식 통과.
  DNS 미존재 호스트로 실제 연결 시도 후 네트워크 에러.

### TC-6 (대조군)
- **입력값**: _(실제 sandbox RDS 엔드포인트)_
- **클릭한 버튼**: 단순히 입력만함
- **에러 메시지 전체**: N/A
- **판단**:

---

## 결론

### URL 검증 방식 판단

- [x] **클라이언트 사이드 정규식** — 입력 즉시 (서버 요청 없이) `Invalid Format` 표시 (TC1~3)
- [x] **서버 사이드 연결 시도** — `.rds.amazonaws.com` 형식 통과 시 실제 TCP 연결 시도 (TC4 확인)
- [ ] **DNS 조회 후 추가 검증** — 미확인 (실제 IP가 RDS 소유인지 추가 검증하는지 불명)

추정 정규식 (TC1~4 패턴 기반):
```
^[^.]+\.[^.]+\.[^.]+\.rds\.amazonaws\.com(:\d+)?$
```
→ 3개 섹션 + `.rds.amazonaws.com` + 선택적 포트

### Phase 2 진행 방향

- [x] **TC 1~3 모두 차단**: 가설 A 입증 — `.rds.amazonaws.com` 미포함 도메인은 입력 불가
- [x] **TC 4 연결 시도 확인**: DC가 실제 TCP 연결 시도함 — **핵심 발견**
  - 만약 `.rds.amazonaws.com`으로 끝나는 호스트명이 HAProxy EIP로 DNS 조회된다면 연결 가능성 있음
  - **문제**: `rds.amazonaws.com`은 AWS 예약 도메인 → 우리가 서브도메인 생성 불가
  - **결론**: L4 Proxy 기술 자체는 동작 가능하나, DC URL 검증 우회 수단(DNS 제어)이 없어 실질적 우회 불가

**Phase 2 실행 여부**: 
- HAProxy + RDS 구축은 "L4 Proxy 자체는 기술적으로 동작한다"는 보조 근거로 진행 가능
- 단, DNS 우회 불가로 인해 DC 연동 자체는 불가 판정 예상
- 법무팀 보고용 완전한 근거를 위해 Phase 2 진행 권장

---

_검증일: &nbsp;&nbsp;&nbsp;&nbsp; / 검증자: 유수종_
