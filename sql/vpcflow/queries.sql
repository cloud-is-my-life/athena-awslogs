-- =============================================================
-- VPC Flow Log 쿼리 모음
-- 테이블: aws_logs.vpc_flow
-- 파티션 필터 항상 포함할 것 — 없으면 전체 스캔
--
-- DDL 파일별 WHERE 파티션 패턴:
--   text-nohive-daily / parquet-nohive-daily (기본값):
--     WHERE dt = '2026/04/05'
--     WHERE dt BETWEEN '2026/04/01' AND '2026/04/05'
--
--   text-nohive-hourly / parquet-nohive-hourly:
--     WHERE dt = '2026/04/05' AND hour = '09'
--
--   text-hive-daily / parquet-hive-daily:
--     WHERE year = '2026' AND month = '04' AND day = '05'
--
--   text-hive-hourly / parquet-hive-hourly:
--     WHERE year = '2026' AND month = '04' AND day = '05' AND hour = '09'
--
-- 아래 쿼리들은 기본값(nohive-daily) 기준으로 작성됨
-- 다른 DDL 사용 시 WHERE dt = ... 부분만 위 패턴으로 교체
--
-- 프로토콜 번호 참고:
--   1  = ICMP
--   6  = TCP
--   17 = UDP
--
-- 시간 변환: from_unixtime(`start`) → 사람이 읽을 수 있는 시간
-- =============================================================


-- -------------------------------------------------------------
-- 1. REJECT된 트래픽 전체 조회
--    (보안 그룹 또는 NACL에 의해 차단된 접근)
-- -------------------------------------------------------------
SELECT
  from_unixtime(`start`) AS start_time,
  srcaddr,
  dstaddr,
  srcport,
  dstport,
  protocol,
  packets,
  bytes,
  interface_id
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'REJECT'
ORDER BY `start` DESC;


-- -------------------------------------------------------------
-- 2. 외부에서 SSH(22) / RDP(3389) 접근 시도
--    (내부 IP 대역 제외하고 집계)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  dstport,
  action,
  COUNT(*) AS attempt_count,
  SUM(packets) AS total_packets
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND dstport IN (22, 3389)
  AND srcaddr NOT LIKE '10.%'
  AND srcaddr NOT LIKE '172.16.%'
  AND srcaddr NOT LIKE '172.17.%'
  AND srcaddr NOT LIKE '172.18.%'
  AND srcaddr NOT LIKE '172.19.%'
  AND srcaddr NOT LIKE '172.20.%'
  AND srcaddr NOT LIKE '172.21.%'
  AND srcaddr NOT LIKE '172.22.%'
  AND srcaddr NOT LIKE '172.23.%'
  AND srcaddr NOT LIKE '172.24.%'
  AND srcaddr NOT LIKE '172.25.%'
  AND srcaddr NOT LIKE '172.26.%'
  AND srcaddr NOT LIKE '172.27.%'
  AND srcaddr NOT LIKE '172.28.%'
  AND srcaddr NOT LIKE '172.29.%'
  AND srcaddr NOT LIKE '172.30.%'
  AND srcaddr NOT LIKE '172.31.%'
  AND srcaddr NOT LIKE '192.168.%'
GROUP BY srcaddr, dstaddr, dstport, action
ORDER BY attempt_count DESC;


-- -------------------------------------------------------------
-- 3. 프로토콜별 트래픽 집계
-- -------------------------------------------------------------
SELECT
  protocol,
  CASE protocol
    WHEN 1  THEN 'ICMP'
    WHEN 6  THEN 'TCP'
    WHEN 17 THEN 'UDP'
    ELSE CAST(protocol AS VARCHAR)
  END          AS protocol_name,
  action,
  COUNT(*)     AS flow_count,
  SUM(packets) AS total_packets,
  SUM(bytes)   AS total_bytes
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
GROUP BY protocol, action
ORDER BY total_bytes DESC;


-- -------------------------------------------------------------
-- 4. ENI별 트래픽 Top 10
--    (트래픽이 집중되는 리소스 파악)
-- -------------------------------------------------------------
SELECT
  interface_id,
  COUNT(*)     AS flow_count,
  SUM(bytes)   AS total_bytes,
  SUM(packets) AS total_packets,
  COUNT_IF(action = 'REJECT') AS reject_count
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
GROUP BY interface_id
ORDER BY total_bytes DESC
LIMIT 10;


-- -------------------------------------------------------------
-- 5. 출발지 IP별 REJECT 횟수 Top 10
--    (반복 차단되는 의심 IP)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  COUNT(*)     AS reject_count,
  SUM(packets) AS total_packets,
  COUNT(DISTINCT dstport) AS targeted_ports
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'REJECT'
GROUP BY srcaddr
ORDER BY reject_count DESC
LIMIT 10;


-- -------------------------------------------------------------
-- 6. 특정 IP와의 전체 통신 내역
--    (의심 IP 조사 — 양방향 모두 포함)
-- -------------------------------------------------------------
SELECT
  from_unixtime(`start`) AS start_time,
  srcaddr,
  dstaddr,
  srcport,
  dstport,
  protocol,
  packets,
  bytes,
  action
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND (srcaddr = '198.51.100.5' OR dstaddr = '198.51.100.5')
ORDER BY `start`;


-- -------------------------------------------------------------
-- 7. 특정 목적지 포트로 가는 트래픽
--    (특정 서비스 트래픽 분석 — 예: HTTPS 443)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  action,
  COUNT(*)   AS flow_count,
  SUM(bytes) AS total_bytes
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND dstport = 443
GROUP BY srcaddr, dstaddr, action
ORDER BY total_bytes DESC
LIMIT 20;


-- -------------------------------------------------------------
-- 8. 시간대별(10분 단위) 트래픽 추이
--    (트래픽 급증 시점 파악)
-- -------------------------------------------------------------
SELECT
  from_unixtime((`start` / 600) * 600) AS time_bucket,
  SUM(bytes)   AS total_bytes,
  SUM(packets) AS total_packets,
  COUNT(*)     AS flow_count,
  COUNT_IF(action = 'REJECT') AS reject_count
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
GROUP BY (`start` / 600) * 600
ORDER BY time_bucket;


-- -------------------------------------------------------------
-- 9. 내부 ↔ 외부 트래픽 구분
--    (어떤 내부 서버가 외부와 통신하는지)
-- -------------------------------------------------------------
SELECT
  interface_id,
  srcaddr,
  CASE
    WHEN dstaddr LIKE '10.%'
      OR dstaddr LIKE '172.16.%' OR dstaddr LIKE '172.17.%'
      OR dstaddr LIKE '172.18.%' OR dstaddr LIKE '172.19.%'
      OR dstaddr LIKE '172.20.%' OR dstaddr LIKE '172.21.%'
      OR dstaddr LIKE '172.22.%' OR dstaddr LIKE '172.23.%'
      OR dstaddr LIKE '172.24.%' OR dstaddr LIKE '172.25.%'
      OR dstaddr LIKE '172.26.%' OR dstaddr LIKE '172.27.%'
      OR dstaddr LIKE '172.28.%' OR dstaddr LIKE '172.29.%'
      OR dstaddr LIKE '172.30.%' OR dstaddr LIKE '172.31.%'
      OR dstaddr LIKE '192.168.%'
    THEN 'internal'
    ELSE 'external'
  END          AS traffic_type,
  SUM(bytes)   AS total_bytes,
  COUNT(*)     AS flow_count
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'ACCEPT'
GROUP BY interface_id, srcaddr,
  CASE
    WHEN dstaddr LIKE '10.%'
      OR dstaddr LIKE '172.16.%' OR dstaddr LIKE '172.17.%'
      OR dstaddr LIKE '172.18.%' OR dstaddr LIKE '172.19.%'
      OR dstaddr LIKE '172.20.%' OR dstaddr LIKE '172.21.%'
      OR dstaddr LIKE '172.22.%' OR dstaddr LIKE '172.23.%'
      OR dstaddr LIKE '172.24.%' OR dstaddr LIKE '172.25.%'
      OR dstaddr LIKE '172.26.%' OR dstaddr LIKE '172.27.%'
      OR dstaddr LIKE '172.28.%' OR dstaddr LIKE '172.29.%'
      OR dstaddr LIKE '172.30.%' OR dstaddr LIKE '172.31.%'
      OR dstaddr LIKE '192.168.%'
    THEN 'internal'
    ELSE 'external'
  END
ORDER BY total_bytes DESC;


-- -------------------------------------------------------------
-- 10. NODATA / SKIPDATA 인터페이스 확인
--     (로그가 누락된 ENI 파악)
-- -------------------------------------------------------------
SELECT
  interface_id,
  log_status,
  COUNT(*) AS record_count
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND log_status != 'OK'
GROUP BY interface_id, log_status
ORDER BY record_count DESC;


-- -------------------------------------------------------------
-- 11. 대용량 트래픽 세션 (bytes 기준 Top 10)
--     (데이터 유출 의심 세션 파악)
-- -------------------------------------------------------------
SELECT
  from_unixtime(`start`) AS start_time,
  srcaddr,
  dstaddr,
  srcport,
  dstport,
  protocol,
  bytes,
  packets,
  action
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
ORDER BY bytes DESC
LIMIT 10;


-- -------------------------------------------------------------
-- 12. DNS 쿼리 트래픽 (UDP 53)
--     (외부 DNS 서버 통신 여부 — DNS 터널링 탐지)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  action,
  COUNT(*)     AS query_count,
  SUM(bytes)   AS total_bytes
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND dstport = 53
  AND protocol = 17
GROUP BY srcaddr, dstaddr, action
ORDER BY query_count DESC;


-- -------------------------------------------------------------
-- 13. 포트 스캔 탐지
--     (단일 소스가 하나의 타겟에 50개 이상 포트 접근 시도)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  COUNT(DISTINCT dstport)       AS ports_scanned,
  COUNT(*)                      AS total_flows,
  MIN(from_unixtime(`start`))   AS first_seen,
  MAX(from_unixtime(`start`))   AS last_seen
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'REJECT'
  AND log_status = 'OK'
GROUP BY srcaddr, dstaddr
HAVING COUNT(DISTINCT dstport) > 50
ORDER BY ports_scanned DESC;


-- -------------------------------------------------------------
-- 14. 데이터 유출 의심 탐지
--     (내부 → 외부 단일 IP로 100MB 이상 전송)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  COUNT(*)                                  AS flow_count,
  SUM(packets)                              AS total_packets,
  ROUND(SUM(bytes) / 1024.0 / 1024.0, 2)   AS mb_transferred,
  MIN(from_unixtime(`start`))               AS first_flow,
  MAX(from_unixtime(`start`))               AS last_flow
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'ACCEPT'
  AND log_status = 'OK'
  AND (srcaddr LIKE '10.%' OR srcaddr LIKE '172.16.%' OR srcaddr LIKE '192.168.%')
  AND NOT (dstaddr LIKE '10.%' OR dstaddr LIKE '172.16.%' OR dstaddr LIKE '192.168.%')
GROUP BY srcaddr, dstaddr
HAVING SUM(bytes) > 104857600
ORDER BY mb_transferred DESC
LIMIT 25;


-- -------------------------------------------------------------
-- 15. 내부 횡이동(Lateral Movement) 탐지
--     (내부 → 내부, 비표준 포트 TCP 통신)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  dstport,
  protocol,
  COUNT(*)                      AS flow_count,
  SUM(bytes)                    AS total_bytes,
  MIN(from_unixtime(`start`))   AS first_seen,
  MAX(from_unixtime(`start`))   AS last_seen
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'ACCEPT'
  AND log_status = 'OK'
  AND (srcaddr LIKE '10.%' OR srcaddr LIKE '172.16.%' OR srcaddr LIKE '192.168.%')
  AND (dstaddr LIKE '10.%' OR dstaddr LIKE '172.16.%' OR dstaddr LIKE '192.168.%')
  AND dstport NOT IN (22, 80, 443, 3306, 5432, 6379, 8080, 8443, 2049, 9200, 9300)
  AND protocol = 6
GROUP BY srcaddr, dstaddr, dstport, protocol
HAVING COUNT(*) > 10
ORDER BY flow_count DESC
LIMIT 50;


-- -------------------------------------------------------------
-- 16. Top Talkers (소스-목적지 쌍 전송량 Top 30)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  dstport,
  CASE protocol
    WHEN 6  THEN 'TCP'
    WHEN 17 THEN 'UDP'
    WHEN 1  THEN 'ICMP'
    ELSE CAST(protocol AS VARCHAR)
  END                                         AS protocol_name,
  COUNT(*)                                    AS flow_count,
  SUM(packets)                                AS total_packets,
  ROUND(SUM(bytes) / 1024.0 / 1024.0, 2)     AS mb_transferred
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'ACCEPT'
  AND log_status = 'OK'
GROUP BY srcaddr, dstaddr, dstport, protocol
ORDER BY mb_transferred DESC
LIMIT 30;


-- -------------------------------------------------------------
-- 17. ICMP 플러드 탐지
--     (protocol=1, 패킷 10,000건 초과)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  dstaddr,
  COUNT(*)       AS flow_records,
  SUM(packets)   AS total_packets,
  SUM(bytes)     AS total_bytes,
  MIN(from_unixtime(`start`)) AS first_seen,
  MAX(from_unixtime(`start`)) AS last_seen,
  ROUND(
    CAST(SUM(packets) AS DOUBLE)
    / NULLIF(MAX(`end`) - MIN(`start`), 0),
  2)             AS avg_pps
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND protocol = 1
  AND log_status = 'OK'
GROUP BY srcaddr, dstaddr
HAVING SUM(packets) > 10000
ORDER BY total_packets DESC
LIMIT 25;


-- -------------------------------------------------------------
-- 18. 소스 IP별 ACCEPT/REJECT 비율
--     (내부 IP 중 REJECT 비율이 높으면 이상 징후)
-- -------------------------------------------------------------
SELECT
  srcaddr,
  SUM(CASE WHEN action = 'ACCEPT' THEN 1 ELSE 0 END) AS accepted,
  SUM(CASE WHEN action = 'REJECT' THEN 1 ELSE 0 END) AS rejected,
  COUNT(*)                                            AS total_flows,
  ROUND(
    100.0 * SUM(CASE WHEN action = 'REJECT' THEN 1 ELSE 0 END)
    / NULLIF(COUNT(*), 0),
  2)                                                  AS reject_pct
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND log_status = 'OK'
  AND (srcaddr LIKE '10.%' OR srcaddr LIKE '172.16.%' OR srcaddr LIKE '192.168.%')
GROUP BY srcaddr
HAVING COUNT(*) > 100
ORDER BY reject_pct DESC
LIMIT 30;


-- -------------------------------------------------------------
-- 19. ENI간 내부 트래픽 Top (Cross-AZ 분석 기초)
--     (표준 Flow Log에는 AZ 정보 없음 — ENI 단위로 집계 후
--      describe-network-interfaces 결과와 대조하여 AZ 매핑)
-- -------------------------------------------------------------
SELECT
  interface_id                              AS src_eni,
  srcaddr,
  dstaddr,
  COUNT(*)                                  AS flow_count,
  ROUND(SUM(bytes) / 1024.0 / 1024.0, 2)   AS mb_transferred,
  SUM(packets)                              AS total_packets
FROM aws_logs.vpc_flow
WHERE dt = '2026/04/04'
  AND action = 'ACCEPT'
  AND log_status = 'OK'
  AND (srcaddr LIKE '10.%' OR srcaddr LIKE '172.16.%' OR srcaddr LIKE '192.168.%')
  AND (dstaddr LIKE '10.%' OR dstaddr LIKE '172.16.%' OR dstaddr LIKE '192.168.%')
GROUP BY interface_id, srcaddr, dstaddr
ORDER BY mb_transferred DESC
LIMIT 50;


-- -------------------------------------------------------------
-- 20. 미사용 ENI 탐지
--     (7일간 ACCEPT 0건 — 정리 대상 후보)
-- -------------------------------------------------------------
SELECT
  interface_id,
  COUNT(*)                                                    AS total_records,
  SUM(CASE WHEN action = 'ACCEPT' THEN 1 ELSE 0 END)        AS accepted_flows,
  SUM(CASE WHEN action = 'REJECT' THEN 1 ELSE 0 END)        AS rejected_flows,
  SUM(CASE WHEN log_status = 'NODATA' THEN 1 ELSE 0 END)    AS nodata_intervals,
  MIN(dt) AS earliest_dt,
  MAX(dt) AS latest_dt
FROM aws_logs.vpc_flow
WHERE dt BETWEEN '2026/03/29' AND '2026/04/04'
GROUP BY interface_id
HAVING SUM(CASE WHEN action = 'ACCEPT' THEN 1 ELSE 0 END) = 0
ORDER BY total_records DESC;
