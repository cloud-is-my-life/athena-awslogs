-- =============================================================
-- ALB Access Log 쿼리 모음
-- 테이블: aws_logs.alb
-- 파티션 필터(dt) 항상 포함할 것 — 없으면 전체 스캔
-- =============================================================


-- -------------------------------------------------------------
-- 1. 5xx 에러 요청 전체 조회
--    (서버 에러 — 타겟 또는 ALB 내부 문제)
-- -------------------------------------------------------------
SELECT
  time,
  client_ip,
  request_verb,
  request_url,
  elb_status_code,
  target_status_code,
  target_processing_time,
  target_ip
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND elb_status_code BETWEEN 500 AND 599
ORDER BY time DESC;


-- -------------------------------------------------------------
-- 2. 4xx 에러 요청 전체 조회
--    (클라이언트 에러 — 잘못된 요청, 인증 실패, 없는 경로)
-- -------------------------------------------------------------
SELECT
  time,
  client_ip,
  request_verb,
  request_url,
  elb_status_code,
  user_agent
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND elb_status_code BETWEEN 400 AND 499
ORDER BY time DESC;


-- -------------------------------------------------------------
-- 3. 상태 코드별 요청 수 집계
-- -------------------------------------------------------------
SELECT
  elb_status_code,
  COUNT(*) AS request_count,
  ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY elb_status_code
ORDER BY elb_status_code;


-- -------------------------------------------------------------
-- 4. 응답 시간이 느린 요청 Top 20
--    (target_processing_time 기준 — 타겟 병목 찾기)
-- -------------------------------------------------------------
SELECT
  time,
  client_ip,
  request_verb,
  request_url,
  target_processing_time,
  elb_status_code,
  target_ip
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND target_processing_time >= 1.0
ORDER BY target_processing_time DESC
LIMIT 20;


-- -------------------------------------------------------------
-- 5. 클라이언트 IP별 요청 수 Top 10
--    (트래픽 과다 발생 IP, DDoS 의심 IP 식별)
-- -------------------------------------------------------------
SELECT
  client_ip,
  COUNT(*)        AS request_count,
  SUM(sent_bytes) AS total_sent_bytes,
  COUNT_IF(elb_status_code BETWEEN 400 AND 599) AS error_count
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY client_ip
ORDER BY request_count DESC
LIMIT 10;


-- -------------------------------------------------------------
-- 6. URL 경로별 요청 수 및 평균 응답 시간
--    (부하 집중 경로 파악)
-- -------------------------------------------------------------
SELECT
  request_verb,
  request_url,
  COUNT(*)                              AS request_count,
  ROUND(AVG(target_processing_time), 3) AS avg_target_time,
  ROUND(MAX(target_processing_time), 3) AS max_target_time,
  COUNT_IF(elb_status_code >= 500)      AS error_5xx_count
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY request_verb, request_url
ORDER BY request_count DESC
LIMIT 20;


-- -------------------------------------------------------------
-- 7. 시간대별(1시간 단위) 요청 수 및 에러율
-- -------------------------------------------------------------
SELECT
  date_trunc('hour', from_iso8601_timestamp(time)) AS hour,
  COUNT(*) AS total_requests,
  COUNT_IF(elb_status_code BETWEEN 500 AND 599)    AS errors_5xx,
  COUNT_IF(elb_status_code BETWEEN 400 AND 499)    AS errors_4xx,
  ROUND(
    COUNT_IF(elb_status_code >= 400) * 100.0 / COUNT(*),
    2
  ) AS error_rate_pct
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY date_trunc('hour', from_iso8601_timestamp(time))
ORDER BY hour;


-- -------------------------------------------------------------
-- 8. 타겟별 요청 수 및 에러 수
--    (어떤 타겟(EC2)에서 에러가 많이 나는지 파악)
-- -------------------------------------------------------------
SELECT
  target_ip,
  target_port,
  COUNT(*)                                         AS request_count,
  COUNT_IF(target_status_code = '500')             AS error_500,
  COUNT_IF(target_status_code = '502')             AS error_502,
  COUNT_IF(target_status_code = '503')             AS error_503,
  ROUND(AVG(target_processing_time), 3)            AS avg_target_time
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND target_ip != '-'
GROUP BY target_ip, target_port
ORDER BY error_500 + error_502 + error_503 DESC;


-- -------------------------------------------------------------
-- 9. User-Agent별 요청 수
--    (봇, 크롤러, 특정 클라이언트 식별)
-- -------------------------------------------------------------
SELECT
  user_agent,
  COUNT(*) AS request_count
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY user_agent
ORDER BY request_count DESC
LIMIT 20;


-- -------------------------------------------------------------
-- 10. TLS 버전별 요청 수
--     (구버전 TLS 사용 클라이언트 파악)
-- -------------------------------------------------------------
SELECT
  ssl_protocol,
  ssl_cipher,
  COUNT(*) AS request_count
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND ssl_protocol != '-'
GROUP BY ssl_protocol, ssl_cipher
ORDER BY request_count DESC;


-- -------------------------------------------------------------
-- 11. 전송량(bytes) 기준 Top 요청
--     (대용량 응답 발생 경로 파악)
-- -------------------------------------------------------------
SELECT
  time,
  client_ip,
  request_verb,
  request_url,
  sent_bytes,
  received_bytes,
  elb_status_code
FROM aws_logs.alb
WHERE dt = '2026/04/04'
ORDER BY sent_bytes DESC
LIMIT 10;


-- -------------------------------------------------------------
-- 12. 특정 URL 패턴 요청 조회 (LIKE 사용)
-- -------------------------------------------------------------
SELECT
  time,
  client_ip,
  request_verb,
  request_url,
  elb_status_code,
  target_processing_time
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND request_url LIKE '%/api/%'
ORDER BY time DESC;


-- -------------------------------------------------------------
-- 13. ALB가 타겟에 연결 못한 요청
--     (target_ip = '-' → 타겟 없음/헬스체크 실패)
-- -------------------------------------------------------------
SELECT
  time,
  client_ip,
  request_verb,
  request_url,
  elb_status_code,
  actions_executed
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND (target_ip = '-' OR target_ip IS NULL)
ORDER BY time DESC;


-- -------------------------------------------------------------
-- 14. CTAS — 5xx 에러 로그만 Parquet으로 저장
--     (반복 분석 시 스캔 비용 절감)
-- -------------------------------------------------------------
CREATE TABLE aws_logs.alb_5xx_parquet
WITH (
  format            = 'PARQUET',
  write_compression = 'SNAPPY',
  external_location = 's3://my-log-bucket/athena-results/alb-5xx/'
)
AS
SELECT
  time,
  client_ip,
  request_verb,
  request_url,
  elb_status_code,
  target_status_code,
  target_processing_time,
  user_agent,
  target_ip
FROM aws_logs.alb
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND elb_status_code BETWEEN 500 AND 599;


-- =============================================================
-- 아래 쿼리는 오픈소스 레퍼런스에서 수집한 프로덕션 패턴
-- Sources:
--   [1] aws/elastic-load-balancing-tools @ e39fb8a
--       https://github.com/aws/elastic-load-balancing-tools/blob/e39fb8a6caf535b92280a91b019bf9907cd4c299/amazon-athena-for-elb/Analyzing_ALB_Access_Logs_with_Amazon_Athena.md
--   [2] maxtacu/athena-queries.md (gist)
--       https://gist.github.com/maxtacu/77779f7999e20bbd467ad802c016b196
--   [3] oneuptime blog — ALB + Athena (2026-02-12)
--       https://oneuptime.com/blog/post/2026-02-12-use-athena-with-alb-access-logs/view
--   [4] opensearch-project/opensearch-catalog @ 3194cac
--       https://github.com/opensearch-project/opensearch-catalog/blob/3194cace10765956333f812517f969418e7ac37c/integrations/observability/amazon_elb/assets/queries/target_traffic_imbalance-1.0.0.sql
-- =============================================================


-- -------------------------------------------------------------
-- 15. 엔드포인트별 응답 시간 백분위수 (p50 / p95 / p99)
--     (SLA 위반 엔드포인트 식별 — 100건 이상 요청만 포함)
--     Source: [3] oneuptime blog — Latency Distribution
-- -------------------------------------------------------------
SELECT
  request_verb,
  request_url,
  COUNT(*)                                                          AS request_count,
  ROUND(AVG(target_processing_time) * 1000, 1)                     AS avg_ms,
  ROUND(APPROX_PERCENTILE(target_processing_time, 0.50) * 1000, 1) AS p50_ms,
  ROUND(APPROX_PERCENTILE(target_processing_time, 0.95) * 1000, 1) AS p95_ms,
  ROUND(APPROX_PERCENTILE(target_processing_time, 0.99) * 1000, 1) AS p99_ms,
  ROUND(MAX(target_processing_time) * 1000, 1)                     AS max_ms
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND target_processing_time >= 0
GROUP BY request_verb, request_url
HAVING COUNT(*) > 100
ORDER BY p99_ms DESC
LIMIT 20;


-- -------------------------------------------------------------
-- 16. 전체 트래픽 요약 (RPS, 평균 요청 크기, 시간 범위)
--     (인시던트 리포트용 — 하루 전체 스냅샷)
--     Source: [1] aws/elastic-load-balancing-tools — Summary of ELB
-- -------------------------------------------------------------
SELECT
  COUNT(*)                                                                AS total_requests,
  COUNT(*) / date_diff(
    'second',
    date_parse(MIN(time), '%Y-%m-%dT%H:%i:%s.%fZ'),
    date_parse(MAX(time), '%Y-%m-%dT%H:%i:%s.%fZ')
  )                                                                       AS requests_per_second,
  ROUND(AVG(received_bytes + sent_bytes), 0)                              AS avg_request_size_bytes,
  ROUND(SUM(sent_bytes) / 1024.0 / 1024.0 / 1024.0, 3)                  AS total_sent_gb,
  MIN(time)                                                               AS start_time,
  MAX(time)                                                               AS end_time
FROM aws_logs.alb
WHERE dt = '2026/04/04';


-- -------------------------------------------------------------
-- 17. 분당 요청 수 급증 IP 탐지 (브루트포스 / 레이트 스파이크)
--     (분당 100건 초과 IP — 공격 또는 잘못된 클라이언트)
--     Source: [3] oneuptime blog — Suspicious Rate Patterns
-- -------------------------------------------------------------
SELECT
  client_ip,
  DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i') AS minute,
  COUNT(*)                                                     AS requests_per_minute,
  COUNT_IF(elb_status_code BETWEEN 400 AND 499)               AS client_errors,
  COUNT_IF(elb_status_code BETWEEN 500 AND 599)               AS server_errors
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY
  client_ip,
  DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i')
HAVING COUNT(*) > 100
ORDER BY requests_per_minute DESC
LIMIT 50;


-- -------------------------------------------------------------
-- 18. 봇 의심 User-Agent 탐지
--     (단일 UA가 다수 IP에서 대량 요청 — 분산 봇 패턴)
--     Source: [3] oneuptime blog — Potential Bot Traffic
-- -------------------------------------------------------------
SELECT
  user_agent,
  COUNT(DISTINCT client_ip) AS unique_ips,
  COUNT(*)                  AS total_requests,
  COUNT(DISTINCT request_url) AS unique_urls,
  ROUND(COUNT(*) * 1.0 / COUNT(DISTINCT client_ip), 1) AS req_per_ip
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY user_agent
HAVING COUNT(*) > 500
ORDER BY total_requests DESC
LIMIT 30;


-- -------------------------------------------------------------
-- 19. 에러율 5% 초과 URL 목록
--     (정상 트래픽이 있으면서 에러율이 높은 경로 — 배포 버그 탐지)
--     Source: [2] maxtacu gist — URLs with High Traffic but High Error Rates
-- -------------------------------------------------------------
WITH total AS (
  SELECT
    request_url,
    COUNT(*) AS total_requests
  FROM aws_logs.alb
  WHERE dt = '2026/04/04'
  GROUP BY request_url
),
errors AS (
  SELECT
    request_url,
    COUNT(*) AS error_requests
  FROM aws_logs.alb
  WHERE dt = '2026/04/04'
    AND elb_status_code >= 500
  GROUP BY request_url
)
SELECT
  t.request_url,
  t.total_requests,
  COALESCE(e.error_requests, 0)                                        AS error_requests,
  ROUND(COALESCE(e.error_requests, 0) * 100.0 / t.total_requests, 2)  AS error_rate_pct
FROM total t
LEFT JOIN errors e ON t.request_url = e.request_url
WHERE COALESCE(e.error_requests, 0) * 100.0 / t.total_requests > 5
  AND t.total_requests >= 50   -- 소량 요청 노이즈 제거
ORDER BY error_rate_pct DESC
LIMIT 20;


-- -------------------------------------------------------------
-- 20. 타겟별 트래픽 분산 비율
--     (특정 타겟에 트래픽 쏠림 현상 탐지 — 로드밸런싱 불균형)
--     Source: [4] opensearch-catalog — target_traffic_imbalance
-- -------------------------------------------------------------
SELECT
  target_ip,
  target_port,
  COUNT(*)                                                AS request_count,
  ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2)    AS traffic_pct,
  ROUND(AVG(target_processing_time) * 1000, 1)           AS avg_latency_ms
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND target_ip != '-'
GROUP BY target_ip, target_port
ORDER BY request_count DESC;


-- -------------------------------------------------------------
-- 21. 비정상 HTTP 요청 분류 (classification 필드)
--     (HTTP 스펙 위반 요청 — WAF 우회 시도, 스캐너 탐지)
--     Source: [1] aws/elastic-load-balancing-tools — Non-Compliant HTTP
-- -------------------------------------------------------------
SELECT
  classification,
  classification_reason,
  request_verb,
  COUNT(*) AS request_count
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND classification IS NOT NULL
  AND classification != '-'
GROUP BY classification, classification_reason, request_verb
ORDER BY request_count DESC
LIMIT 50;


-- -------------------------------------------------------------
-- 22. 일별 에러 추이 (다중 날짜 범위)
--     (배포 전후 에러율 비교, 주간 트렌드 파악)
--     Source: [2] maxtacu gist — Total Requests with HTTP Errors by Day
-- -------------------------------------------------------------
SELECT
  dt,
  COUNT(*)                                              AS total_requests,
  COUNT_IF(elb_status_code BETWEEN 500 AND 599)        AS errors_5xx,
  COUNT_IF(elb_status_code BETWEEN 400 AND 499)        AS errors_4xx,
  ROUND(
    COUNT_IF(elb_status_code >= 500) * 100.0 / COUNT(*),
    2
  )                                                     AS error_rate_5xx_pct
FROM aws_logs.alb
WHERE dt BETWEEN '2026/03/29' AND '2026/04/04'
GROUP BY dt
ORDER BY dt;


-- -------------------------------------------------------------
-- 23. Lambda 타겟 에러 원인 분석
--     (ALB → Lambda 연동 시 호출 실패 원인 파악)
--     Source: [2] maxtacu gist — Lambda Error Insights
-- -------------------------------------------------------------
SELECT
  lambda_error_reason,
  COUNT(*)                              AS error_count,
  COUNT(DISTINCT client_ip)             AS affected_clients,
  MIN(time)                             AS first_seen,
  MAX(time)                             AS last_seen
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND lambda_error_reason IS NOT NULL
  AND lambda_error_reason != '-'
GROUP BY lambda_error_reason
ORDER BY error_count DESC;


-- -------------------------------------------------------------
-- 24. ALB 자체 오류 vs 타겟 오류 구분
--     (elb_status_code=5xx이지만 target_status_code='-' → ALB 자체 문제)
--     (예: 502 = 타겟 연결 실패, 503 = 타겟 없음, 504 = 타겟 타임아웃)
-- -------------------------------------------------------------
SELECT
  elb_status_code,
  CASE
    WHEN target_status_code = '-' THEN 'ALB_ORIGINATED'
    ELSE 'TARGET_ORIGINATED'
  END                                   AS error_source,
  COUNT(*)                              AS request_count,
  COUNT(DISTINCT client_ip)             AS affected_clients,
  COUNT(DISTINCT target_ip)             AS affected_targets
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND elb_status_code BETWEEN 500 AND 599
GROUP BY elb_status_code, error_source
ORDER BY elb_status_code, error_source;


-- -------------------------------------------------------------
-- 25. 분 단위 요청 수 타임라인
--     (인시던트 발생 시각 특정 — 배포/스케일링 이벤트와 대조)
--     Source: [3] oneuptime blog — When did the problem start?
-- -------------------------------------------------------------
SELECT
  DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i') AS minute,
  COUNT(*)                                                     AS total_requests,
  COUNT_IF(elb_status_code BETWEEN 500 AND 599)               AS errors_5xx,
  ROUND(
    COUNT_IF(elb_status_code >= 500) * 100.0 / COUNT(*),
    2
  )                                                            AS error_rate_pct
FROM aws_logs.alb
WHERE dt = '2026/04/04'
GROUP BY DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i')
ORDER BY minute;


-- -------------------------------------------------------------
-- 26. 시간대별 에러율 급증 탐지 (표준편차 기반 이상 탐지)
--     (평균 + 2σ 초과 구간 = 이상 스파이크 — 인시던트 자동 탐지)
--     Ref: Presto/Athena stddev_pop + window CTE pattern
-- -------------------------------------------------------------
WITH per_minute AS (
  SELECT
    DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i') AS minute,
    COUNT(*)                                                     AS total,
    COUNT_IF(elb_status_code BETWEEN 500 AND 599)               AS errors_5xx
  FROM aws_logs.alb
  WHERE dt = '2026/04/04'
  GROUP BY DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i')
),
stats AS (
  SELECT
    AVG(errors_5xx * 1.0)    AS mean_errors,
    STDDEV_POP(errors_5xx)   AS stddev_errors
  FROM per_minute
)
SELECT
  p.minute,
  p.total,
  p.errors_5xx,
  ROUND(p.errors_5xx * 100.0 / NULLIF(p.total, 0), 2) AS error_rate_pct,
  ROUND(s.mean_errors, 2)                              AS mean_errors,
  ROUND(s.mean_errors + 2 * s.stddev_errors, 2)        AS spike_threshold
FROM per_minute p
CROSS JOIN stats s
WHERE p.errors_5xx > s.mean_errors + 2 * s.stddev_errors
ORDER BY p.minute;


-- -------------------------------------------------------------
-- 27. /24 서브넷별 요청 집계 (IP 지역/조직 그룹 분석)
--     (동일 /24 대역에서 대량 요청 → 봇넷 또는 특정 조직 트래픽)
--     Ref: regexp_extract on client_ip for subnet grouping
-- -------------------------------------------------------------
SELECT
  REGEXP_EXTRACT(client_ip, '^(\d+\.\d+\.\d+)\.\d+$', 1) AS subnet_24,
  COUNT(DISTINCT client_ip)                               AS unique_ips,
  COUNT(*)                                                AS total_requests,
  COUNT_IF(elb_status_code BETWEEN 400 AND 499)           AS errors_4xx,
  COUNT_IF(elb_status_code BETWEEN 500 AND 599)           AS errors_5xx,
  ROUND(AVG(target_processing_time) * 1000, 1)            AS avg_latency_ms
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND client_ip NOT LIKE '%:%'   -- IPv6 제외 (별도 처리 필요)
GROUP BY REGEXP_EXTRACT(client_ip, '^(\d+\.\d+\.\d+)\.\d+$', 1)
HAVING COUNT(*) > 200
ORDER BY total_requests DESC
LIMIT 30;


-- -------------------------------------------------------------
-- 28. 리다이렉트 체인 분석
--     (어떤 URL이 어디로 리다이렉트되는지 — 잘못된 301/302 설정 탐지)
--     Ref: maxtacu gist — Top Redirect URLs + actions_executed
-- -------------------------------------------------------------
SELECT
  request_url,
  redirect_url,
  elb_status_code,
  COUNT(*)                  AS redirect_count,
  COUNT(DISTINCT client_ip) AS unique_clients
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND redirect_url IS NOT NULL
  AND redirect_url != '-'
  AND actions_executed LIKE '%redirect%'
GROUP BY request_url, redirect_url, elb_status_code
ORDER BY redirect_count DESC
LIMIT 30;


-- -------------------------------------------------------------
-- 29. conn_trace_id 기반 연결 추적
--     (동일 TCP 연결에서 발생한 요청 묶음 — Keep-Alive 패턴 분석)
--     Ref: AWS docs — conn_trace_id as foreign key to connection logs
-- -------------------------------------------------------------
SELECT
  conn_trace_id,
  COUNT(*)                                                     AS requests_per_conn,
  MIN(time)                                                    AS conn_start,
  MAX(time)                                                    AS conn_end,
  date_diff(
    'millisecond',
    from_iso8601_timestamp(MIN(time)),
    from_iso8601_timestamp(MAX(time))
  )                                                            AS conn_duration_ms,
  COUNT_IF(elb_status_code BETWEEN 500 AND 599)               AS errors_5xx,
  ARBITRARY(client_ip)                                         AS client_ip,
  ARBITRARY(target_ip)                                         AS target_ip
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND conn_trace_id IS NOT NULL
  AND conn_trace_id != '-'
GROUP BY conn_trace_id
HAVING COUNT(*) > 1          -- 단일 요청 연결 제외
ORDER BY requests_per_conn DESC
LIMIT 50;


-- -------------------------------------------------------------
-- 30. 타겟 그룹별 트래픽 분산 (Cross-AZ 불균형 탐지)
--     (target_group_arn 기준 — 특정 TG에 트래픽 쏠림 파악)
--     Ref: aws/elastic-load-balancing-tools — Top 100 backends
-- -------------------------------------------------------------
SELECT
  REGEXP_EXTRACT(target_group_arn, 'targetgroup/([^/]+)/', 1) AS target_group_name,
  target_ip,
  target_port,
  COUNT(*)                                                     AS request_count,
  ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (
    PARTITION BY REGEXP_EXTRACT(target_group_arn, 'targetgroup/([^/]+)/', 1)
  ), 2)                                                        AS pct_within_tg,
  ROUND(AVG(target_processing_time) * 1000, 1)                AS avg_latency_ms,
  COUNT_IF(target_status_code = '500')                         AS errors_500
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND target_ip != '-'
GROUP BY
  REGEXP_EXTRACT(target_group_arn, 'targetgroup/([^/]+)/', 1),
  target_ip,
  target_port
ORDER BY target_group_name, request_count DESC;


-- -------------------------------------------------------------
-- 31. 헬스체크 vs 실제 트래픽 분리
--     (ELB-HealthChecker 제외 후 실제 사용자 트래픽만 집계)
--     Ref: user_agent LIKE '%ELB-HealthChecker%' filter pattern
-- -------------------------------------------------------------
-- 31a. 헬스체크 요청 현황
SELECT
  target_ip,
  target_port,
  target_status_code,
  COUNT(*) AS healthcheck_count
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND user_agent LIKE '%ELB-HealthChecker%'
GROUP BY target_ip, target_port, target_status_code
ORDER BY healthcheck_count DESC;

-- 31b. 실제 사용자 트래픽만 (헬스체크 제외)
SELECT
  DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i') AS minute,
  COUNT(*)                                                     AS real_requests,
  COUNT_IF(elb_status_code BETWEEN 500 AND 599)               AS errors_5xx,
  ROUND(AVG(target_processing_time) * 1000, 1)                AS avg_latency_ms
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND user_agent NOT LIKE '%ELB-HealthChecker%'
  AND user_agent NOT LIKE '%HealthChecker%'
GROUP BY DATE_FORMAT(from_iso8601_timestamp(time), '%Y-%m-%d %H:%i')
ORDER BY minute;


-- -------------------------------------------------------------
-- 32. WebSocket 연결 분석
--     (ws/wss 타입 — 연결 지속 시간, 전송 데이터량)
--     Ref: AWS docs — type field: ws = WebSocket, wss = WebSocket over TLS
-- -------------------------------------------------------------
SELECT
  type,
  client_ip,
  target_ip,
  elb_status_code,
  received_bytes,
  sent_bytes,
  received_bytes + sent_bytes                                  AS total_bytes,
  -- WebSocket은 연결 종료 시 단일 로그 기록 — time이 종료 시각
  time                                                         AS connection_closed_at,
  ROUND(
    (received_bytes + sent_bytes) / 1024.0 / 1024.0,
    3
  )                                                            AS total_mb
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND type IN ('ws', 'wss')
ORDER BY total_bytes DESC
LIMIT 50;

-- WebSocket 연결 집계 요약
SELECT
  type,
  COUNT(*)                                                     AS connection_count,
  COUNT(DISTINCT client_ip)                                    AS unique_clients,
  ROUND(AVG(received_bytes + sent_bytes) / 1024.0, 1)         AS avg_kb_per_conn,
  ROUND(SUM(received_bytes + sent_bytes) / 1024.0 / 1024.0, 2) AS total_mb,
  COUNT_IF(elb_status_code != 101)                             AS failed_upgrades
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND type IN ('ws', 'wss')
GROUP BY type;


-- -------------------------------------------------------------
-- 33. TLS 보안 감사 — 구버전 프로토콜 및 취약 암호 탐지
--     (TLS 1.0/1.1 사용 클라이언트, RC4/DES/NULL 암호 사용 탐지)
--     Ref: dev.classmethod.jp/articles/alblog-tls/ + AWS security policy docs
-- -------------------------------------------------------------
-- 33a. 프로토콜 버전별 분포 (전체)
SELECT
  ssl_protocol,
  COUNT(*)                                                     AS request_count,
  ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2)          AS pct,
  COUNT(DISTINCT client_ip)                                    AS unique_clients
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND ssl_protocol != '-'
  AND ssl_protocol IS NOT NULL
GROUP BY ssl_protocol
ORDER BY request_count DESC;

-- 33b. 구버전 TLS(1.0/1.1) 사용 클라이언트 목록
SELECT
  ssl_protocol,
  ssl_cipher,
  client_ip,
  user_agent,
  COUNT(*) AS request_count
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND ssl_protocol IN ('TLSv1', 'TLSv1.1')
GROUP BY ssl_protocol, ssl_cipher, client_ip, user_agent
ORDER BY request_count DESC
LIMIT 50;

-- 33c. 취약 암호 스위트 사용 탐지 (RC4, DES, NULL, EXPORT, anon)
SELECT
  ssl_cipher,
  ssl_protocol,
  COUNT(*)                  AS request_count,
  COUNT(DISTINCT client_ip) AS unique_clients
FROM aws_logs.alb
WHERE dt = '2026/04/04'
  AND ssl_protocol != '-'
  AND (
    ssl_cipher LIKE '%RC4%'
    OR ssl_cipher LIKE '%DES%'
    OR ssl_cipher LIKE '%NULL%'
    OR ssl_cipher LIKE '%EXPORT%'
    OR ssl_cipher LIKE '%anon%'
    OR ssl_cipher LIKE '%MD5%'
  )
GROUP BY ssl_cipher, ssl_protocol
ORDER BY request_count DESC;
