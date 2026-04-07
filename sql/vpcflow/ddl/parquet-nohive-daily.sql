-- =============================================================
-- VPC Flow Log DDL — Parquet / Hive접두사 OFF / 일별
--
-- 콘솔 설정:
--   로그 파일 형식: Parquet
--   Hive 호환 S3 접두사: 비활성화
--   시간별 로그 파티션: 24시간마다
--
-- S3 경로:
--   vpc-flow/AWSLogs/ACCOUNT/vpcflowlogs/REGION/YYYY/MM/DD/
--
-- Parquet은 바이너리 포맷 — skip.header.line.count 불필요
-- Text 대비 스캔 비용 최대 80% 절감
--
-- WHERE 예시:
--   WHERE dt = '2026/04/05'
-- =============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS aws_logs.vpc_flow (
  version      INT,
  account_id   STRING,
  interface_id STRING,
  srcaddr      STRING,
  dstaddr      STRING,
  srcport      INT,
  dstport      INT,
  protocol     INT,
  packets      BIGINT,
  bytes        BIGINT,
  `start`      BIGINT,
  `end`        BIGINT,
  action       STRING,
  log_status   STRING
)
PARTITIONED BY (dt STRING)
ROW FORMAT SERDE 'org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe'
STORED AS INPUTFORMAT 'org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat'
OUTPUTFORMAT 'org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat'
LOCATION 's3://my-log-bucket/vpc-flow/AWSLogs/123456789012/vpcflowlogs/us-east-1/'
TBLPROPERTIES (
  'projection.enabled'          = 'true',
  'projection.dt.type'          = 'date',
  'projection.dt.format'        = 'yyyy/MM/dd',
  'projection.dt.range'         = '2024/01/01,NOW',
  'projection.dt.interval'      = '1',
  'projection.dt.interval.unit' = 'DAYS',
  'storage.location.template'   = 's3://my-log-bucket/vpc-flow/AWSLogs/123456789012/vpcflowlogs/us-east-1/${dt}'
);
