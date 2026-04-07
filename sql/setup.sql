-- =============================================================
-- 00-setup.sql
-- Athena 데이터베이스 생성
--
-- 실행 전 체크:
--   1. Athena 콘솔 > Settings에서 쿼리 결과 버킷 지정
--      예: s3://my-athena-results-bucket/
--   2. 해당 버킷이 Athena와 같은 리전에 있는지 확인
-- =============================================================

CREATE DATABASE IF NOT EXISTS aws_logs
COMMENT 'AWS 로그 분석용 데이터베이스';
