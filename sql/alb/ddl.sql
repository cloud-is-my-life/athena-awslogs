CREATE EXTERNAL TABLE IF NOT EXISTS aws_logs.alb (
  type                     STRING,
  time                     STRING,
  elb                      STRING,
  client_ip                STRING,
  client_port              INT,
  target_ip                STRING,
  target_port              INT,
  request_processing_time  DOUBLE,
  target_processing_time   DOUBLE,
  response_processing_time DOUBLE,
  elb_status_code          INT,
  target_status_code       STRING,
  received_bytes           BIGINT,
  sent_bytes               BIGINT,
  request_verb             STRING,
  request_url              STRING,
  request_proto            STRING,
  user_agent               STRING,
  ssl_cipher               STRING,
  ssl_protocol             STRING,
  target_group_arn         STRING,
  trace_id                 STRING,
  domain_name              STRING,
  chosen_cert_arn          STRING,
  matched_rule_priority    STRING,
  request_creation_time    STRING,
  actions_executed         STRING,
  redirect_url             STRING,
  lambda_error_reason      STRING,
  target_port_list         STRING,
  target_status_code_list  STRING,
  classification           STRING,
  classification_reason    STRING,
  conn_trace_id            STRING
)
PARTITIONED BY (dt STRING)
ROW FORMAT SERDE 'org.apache.hadoop.hive.serde2.RegexSerDe'
WITH SERDEPROPERTIES (
  'serialization.format' = '1',
  'input.regex' =
    '([^ ]*) ([^ ]*) ([^ ]*) ([^ ]*):([0-9]*) ([^ ]*)[:-]([0-9]*) ([-.0-9]*) ([-.0-9]*) ([-.0-9]*) (|[-0-9]*) (-|[-0-9]*) ([-0-9]*) ([-0-9]*) \"([^ ]*) (.*) (- |[^ ]*)\" \"([^\"]*)\" ([A-Z0-9-_]+) ([A-Za-z0-9.-]*) ([^ ]*) \"([^\"]*)\" \"([^\"]*)\" \"([^\"]*)\" ([-.0-9]*) ([^ ]*) \"([^\"]*)\" \"([^\"]*)\" \"([^ ]*)\" \"([^\\s]+?)\" \"([^\\s]+)\" \"([^ ]*)\" \"([^ ]*)\" ?([^ ]*)? ?( .*)?'
)
STORED AS INPUTFORMAT 'org.apache.hadoop.mapred.TextInputFormat'
OUTPUTFORMAT 'org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat'
LOCATION 's3://athena-logs-alb-101010/alb/AWSLogs/123456789012/elasticloadbalancing/us-east-1/'
TBLPROPERTIES (
  'projection.enabled'          = 'true',
  'projection.dt.type'          = 'date',
  'projection.dt.format'        = 'yyyy/MM/dd',
  'projection.dt.range'         = '2026/01/01,NOW',
  'projection.dt.interval'      = '1',
  'projection.dt.interval.unit' = 'DAYS',
  'storage.location.template'   = 's3://athena-logs-alb-101010/alb/AWSLogs/123456789012/elasticloadbalancing/us-east-1/${dt}'
);

-- 아래부터는 검증용 쿼리

SELECT * FROM aws_logs.alb
WHERE dt = '2026/04/04'
LIMIT 5;
