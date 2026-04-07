-- =============================================================
-- VPC Flow Log DDL — 텍스트 / Hive접두사 ON / 시간별
--
-- 콘솔 설정:
--   로그 파일 형식: 텍스트
--   Hive 호환 S3 접두사: 활성화
--   시간별 로그 파티션: 1시간(60분)마다
--
-- S3 경로:
--   vpc-flow/AWSLogs/ACCOUNT/vpcflowlogs/REGION/year=YYYY/month=MM/day=DD/hour=HH/
--
-- WHERE 예시:
--   WHERE year = '2026' AND month = '04' AND day = '05' AND hour = '09'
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
PARTITIONED BY (year STRING, month STRING, day STRING, hour STRING)
ROW FORMAT DELIMITED
  FIELDS TERMINATED BY ' '
STORED AS INPUTFORMAT 'org.apache.hadoop.mapred.TextInputFormat'
OUTPUTFORMAT 'org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat'
LOCATION 's3://my-log-bucket/vpc-flow/AWSLogs/123456789012/vpcflowlogs/us-east-1/'
TBLPROPERTIES (
  'skip.header.line.count'       = '1',
  'projection.enabled'           = 'true',
  'projection.year.type'         = 'integer',
  'projection.year.range'        = '2024,2030',
  'projection.year.digits'       = '4',
  'projection.month.type'        = 'integer',
  'projection.month.range'       = '1,12',
  'projection.month.digits'      = '2',
  'projection.day.type'          = 'integer',
  'projection.day.range'         = '1,31',
  'projection.day.digits'        = '2',
  'projection.hour.type'         = 'integer',
  'projection.hour.range'        = '0,23',
  'projection.hour.digits'       = '2',
  'storage.location.template'    = 's3://my-log-bucket/vpc-flow/AWSLogs/123456789012/vpcflowlogs/us-east-1/year=${year}/month=${month}/day=${day}/hour=${hour}'
);
