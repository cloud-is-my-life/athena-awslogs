-- =============================================================
-- CloudTrail DDL
--
-- 포맷: JSON ({"Records": [...]} 배열로 래핑)
-- SerDe: org.apache.hive.hcatalog.data.JsonSerDe
-- InputFormat: com.amazon.emr.cloudtrail.CloudTrailInputFormat
--   → Records 배열을 자동으로 풀어서 행 단위로 읽어줌
-- 파티션: Partition Projection (dt = yyyy/MM/dd)
--
-- S3 경로 패턴:
--   s3://BUCKET/cloudtrail/AWSLogs/ACCOUNT/CloudTrail/REGION/YYYY/MM/DD/
--
-- 샘플 데이터 업로드:
--   aws s3 cp ../../sample-data/cloudtrail/sample.json \
--     s3://my-log-bucket/cloudtrail/AWSLogs/123456789012/CloudTrail/us-east-1/2026/04/04/
-- =============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS aws_logs.cloudtrail (
  eventversion        STRING,
  useridentity        STRUCT<
    type:               STRING,
    principalid:        STRING,
    arn:                STRING,
    accountid:          STRING,
    invokedby:          STRING,
    accesskeyid:        STRING,
    username:           STRING,
    sessioncontext:     STRUCT<
      attributes:         STRUCT<
        mfaauthenticated:   STRING,
        creationdate:       STRING
      >,
      sessionissuer:      STRUCT<
        type:               STRING,
        principalid:        STRING,
        arn:                STRING,
        accountid:          STRING,
        username:           STRING
      >
    >
  >,
  eventtime           STRING,
  eventsource         STRING,
  eventname           STRING,
  awsregion           STRING,
  sourceipaddress     STRING,
  useragent           STRING,
  errorcode           STRING,
  errormessage        STRING,
  requestparameters   STRING,
  responseelements    STRING,
  requestid           STRING,
  eventid             STRING,
  eventtype           STRING,
  readonly            STRING,
  recipientaccountid  STRING,
  resources           ARRAY<STRUCT<
    arn:                STRING,
    accountid:          STRING,
    type:               STRING
  >>
)
PARTITIONED BY (dt STRING)
ROW FORMAT SERDE 'org.apache.hive.hcatalog.data.JsonSerDe'
STORED AS INPUTFORMAT 'com.amazon.emr.cloudtrail.CloudTrailInputFormat'
OUTPUTFORMAT 'org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat'
LOCATION 's3://my-log-bucket/AWSLogs/123456789012/CloudTrail/us-east-1/'
TBLPROPERTIES (
  'projection.enabled'          = 'true',
  'projection.dt.type'          = 'date',
  'projection.dt.format'        = 'yyyy/MM/dd',
  'projection.dt.range'         = '2024/01/01,NOW',
  'projection.dt.interval'      = '1',
  'projection.dt.interval.unit' = 'DAYS',
  'storage.location.template'   = 's3://my-log-bucket/AWSLogs/123456789012/CloudTrail/us-east-1/${dt}'
);

-- 생성 직후 확인 — NULL이 나오면 SerDe 또는 LOCATION 경로 오류
SELECT * FROM aws_logs.cloudtrail
WHERE dt = '2026/04/04'
LIMIT 5;
