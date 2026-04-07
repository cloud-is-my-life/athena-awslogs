# ALB Access Log DDL

## 개요

- 포맷: 공백 구분 텍스트 (일부 필드는 큰따옴표로 묶임)
- SerDe: RegexSerDe
- 파티션: Partition Projection (`dt` = `yyyy/MM/dd`)
- 헤더 행 없음

## S3 경로 패턴

```
s3://BUCKET/alb/AWSLogs/ACCOUNT/elasticloadbalancing/REGION/YYYY/MM/DD/
```

## 샘플 데이터 업로드

```bash
aws s3 cp ../../sample-data/alb/sample.log \
  s3://athena-logs-alb-101010/alb/AWSLogs/123456789012/elasticloadbalancing/us-east-1/2026/04/04/
```

## 컬럼 설명

정규식 캡처 그룹 = 컬럼 순서 (1:1 매핑, 34 그룹 + 후행 catch-all).
정규식 수정 시 컬럼 수도 반드시 맞춰야 NULL 방지.

| # | 컬럼 | 타입 | 설명 |
|---|------|------|------|
| 1 | type | STRING | 프로토콜 (http, https, h2, grpcs, ws, wss) |
| 2 | time | STRING | 요청 수신 시간 (ISO 8601) |
| 3 | elb | STRING | ALB 이름 |
| 4 | client_ip | STRING | 클라이언트 IP |
| 5 | client_port | INT | 클라이언트 포트 |
| 6 | target_ip | STRING | 타겟 IP (라우팅 실패 시 `-`) |
| 7 | target_port | INT | 타겟 포트 |
| 8 | request_processing_time | DOUBLE | ALB → 타겟 전달까지 (초) |
| 9 | target_processing_time | DOUBLE | 타겟 처리 시간 (초) |
| 10 | response_processing_time | DOUBLE | ALB → 클라이언트 응답까지 (초) |
| 11 | elb_status_code | INT | ALB가 클라이언트에 반환한 HTTP 상태 코드 |
| 12 | target_status_code | STRING | 타겟이 ALB에 반환한 HTTP 상태 코드 |
| 13 | received_bytes | BIGINT | 요청 크기 (bytes) |
| 14 | sent_bytes | BIGINT | 응답 크기 (bytes) |
| 15 | request_verb | STRING | HTTP 메서드 |
| 16 | request_url | STRING | 요청 URL |
| 17 | request_proto | STRING | HTTP 버전 |
| 18 | user_agent | STRING | User-Agent |
| 19 | ssl_cipher | STRING | TLS 암호화 방식 (HTTP면 `-`) |
| 20 | ssl_protocol | STRING | TLS 버전 (HTTP면 `-`) |
| 21 | target_group_arn | STRING | 타겟 그룹 ARN |
| 22 | trace_id | STRING | X-Amzn-Trace-Id |
| 23 | domain_name | STRING | SNI 도메인 |
| 24 | chosen_cert_arn | STRING | 선택된 인증서 ARN |
| 25 | matched_rule_priority | STRING | 매칭된 리스너 규칙 우선순위 |
| 26 | request_creation_time | STRING | 클라이언트가 요청 보낸 시간 |
| 27 | actions_executed | STRING | ALB가 수행한 액션 |
| 28 | redirect_url | STRING | 리다이렉트 URL |
| 29 | lambda_error_reason | STRING | Lambda 타겟 에러 사유 |
| 30 | target_port_list | STRING | 요청받은 타겟 포트 목록 |
| 31 | target_status_code_list | STRING | 타겟별 상태 코드 목록 |
| 32 | classification | STRING | 분류 (Acceptable, Ambiguous, Severe) |
| 33 | classification_reason | STRING | 분류 사유 코드 |
| 34 | conn_trace_id | STRING | 연결 추적 ID |

> 4번(client:port), 5번(target:port), 13번(request line)은 로그에서 하나의 필드지만 정규식으로 분리하여 각각 2, 2, 3개 컬럼으로 매핑된다.

## 참고

- [Athena ALB DDL 공식 문서](https://docs.aws.amazon.com/athena/latest/ug/create-alb-access-logs-table.html)
- [ALB Access Log 필드 설명](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-access-logs.html)
