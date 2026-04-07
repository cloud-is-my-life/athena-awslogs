-- =============================================================
-- CloudTrail 쿼리 모음
-- 테이블: aws_logs.cloudtrail
-- 파티션 필터(dt) 항상 포함할 것 — 없으면 전체 스캔
-- =============================================================


-- -------------------------------------------------------------
-- 1. 콘솔 로그인 이벤트 조회
--    (누가, 어디서, MFA 썼는지, 성공/실패)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.type                                       AS identity_type,
  useridentity.username                                   AS username,
  useridentity.arn                                        AS arn,
  sourceipaddress,
  useridentity.sessioncontext.attributes.mfaauthenticated AS mfa_used,
  json_extract_scalar(responseelements, '$.ConsoleLogin') AS result
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventname = 'ConsoleLogin'
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 2. 루트 계정 사용 탐지
--    (보안 감사 필수 항목)
-- -------------------------------------------------------------
SELECT
  eventtime,
  eventname,
  eventsource,
  sourceipaddress,
  useragent,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND useridentity.type = 'Root'
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 3. 에러가 발생한 API 호출 (AccessDenied 포함)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS username,
  eventsource,
  eventname,
  errorcode,
  errormessage,
  sourceipaddress
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND errorcode IS NOT NULL
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 4. AccessDenied만 따로 집계
--    (권한 부족 이벤트 빈도 파악)
-- -------------------------------------------------------------
SELECT
  useridentity.username AS username,
  eventsource,
  eventname,
  COUNT(*) AS denied_count
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND errorcode = 'AccessDenied'
GROUP BY useridentity.username, eventsource, eventname
ORDER BY denied_count DESC;


-- -------------------------------------------------------------
-- 5. MFA 미사용 콘솔 로그인
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS username,
  sourceipaddress,
  useridentity.sessioncontext.attributes.mfaauthenticated AS mfa_used
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventname = 'ConsoleLogin'
  AND useridentity.sessioncontext.attributes.mfaauthenticated = 'false'
  AND json_extract_scalar(responseelements, '$.ConsoleLogin') = 'Success'
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 6. 특정 IAM 사용자의 전체 활동 내역
-- -------------------------------------------------------------
SELECT
  eventtime,
  eventsource,
  eventname,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND useridentity.username = 'alice'
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 7. IAM 변경 이벤트 (사용자/역할/정책 생성·수정·삭제)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS actor,
  eventname,
  requestparameters,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'iam.amazonaws.com'
  AND eventname IN (
    'CreateUser',        'DeleteUser',
    'CreateRole',        'DeleteRole',
    'CreateGroup',       'DeleteGroup',
    'AttachUserPolicy',  'DetachUserPolicy',
    'AttachRolePolicy',  'DetachRolePolicy',
    'PutUserPolicy',     'DeleteUserPolicy',
    'CreateAccessKey',   'DeleteAccessKey',
    'UpdateAccessKey',   'CreateLoginProfile',
    'DeleteLoginProfile','UpdateLoginProfile'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 8. S3 버킷·객체 삭제 이벤트
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS username,
  eventname,
  json_extract_scalar(requestparameters, '$.bucketName') AS bucket_name,
  json_extract_scalar(requestparameters, '$.key')        AS object_key,
  sourceipaddress
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 's3.amazonaws.com'
  AND eventname IN ('DeleteBucket', 'DeleteObject', 'DeleteObjects')
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 9. EC2 인스턴스 시작·종료 이벤트
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS username,
  eventname,
  requestparameters,
  sourceipaddress
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'ec2.amazonaws.com'
  AND eventname IN (
    'StartInstances', 'StopInstances',
    'TerminateInstances', 'RunInstances'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 10. 보안 그룹 변경 이벤트
--     (인바운드 규칙 추가/삭제 — 무단 포트 개방 탐지)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS username,
  eventname,
  requestparameters,
  sourceipaddress
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'ec2.amazonaws.com'
  AND eventname IN (
    'AuthorizeSecurityGroupIngress',
    'AuthorizeSecurityGroupEgress',
    'RevokeSecurityGroupIngress',
    'RevokeSecurityGroupEgress',
    'CreateSecurityGroup',
    'DeleteSecurityGroup'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 11. 특정 소스 IP에서 발생한 모든 이벤트
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS username,
  eventsource,
  eventname,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND sourceipaddress = '198.51.100.5'
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 12. 날짜별 이벤트 수 집계 (추세 파악)
-- -------------------------------------------------------------
SELECT
  dt,
  COUNT(*) AS event_count,
  COUNT_IF(errorcode IS NOT NULL) AS error_count,
  COUNT_IF(eventname = 'ConsoleLogin') AS login_count
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
GROUP BY dt
ORDER BY dt;


-- -------------------------------------------------------------
-- 13. 가장 많이 호출된 API Top 10
-- -------------------------------------------------------------
SELECT
  eventsource,
  eventname,
  COUNT(*) AS call_count
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
GROUP BY eventsource, eventname
ORDER BY call_count DESC
LIMIT 10;


-- -------------------------------------------------------------
-- 14. 사용자별 API 호출 수 집계
-- -------------------------------------------------------------
SELECT
  useridentity.type     AS identity_type,
  useridentity.username AS username,
  COUNT(*) AS total_calls,
  COUNT_IF(errorcode IS NOT NULL) AS error_calls
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
GROUP BY useridentity.type, useridentity.username
ORDER BY total_calls DESC;


-- -------------------------------------------------------------
-- 15. CloudTrail 비활성화 또는 설정 변경 탐지
--     (감사 로그 무력화 시도)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username AS username,
  eventname,
  requestparameters,
  sourceipaddress
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'cloudtrail.amazonaws.com'
  AND eventname IN (
    'StopLogging',
    'DeleteTrail',
    'UpdateTrail',
    'PutEventSelectors'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 16. KMS 키 삭제·비활성화 이벤트
--     (암호화 키 무력화 시도 탐지 — 랜섬웨어 선행 지표)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.type                              AS identity_type,
  useridentity.username                          AS username,
  useridentity.sessioncontext.sessionissuer.arn  AS assumed_role_arn,
  eventname,
  json_extract_scalar(requestparameters, '$.keyId') AS key_id,
  json_extract_scalar(requestparameters, '$.pendingWindowInDays') AS deletion_window_days,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'kms.amazonaws.com'
  AND eventname IN (
    'DisableKey',
    'ScheduleKeyDeletion',
    'DeleteImportedKeyMaterial',
    'DisableKeyRotation'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 17. AssumedRole 세션에서 발생한 권한 오류
--     (탈취된 역할 또는 과도한 권한 탐색 시도 탐지)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.arn                               AS caller_arn,
  useridentity.accountid                         AS caller_account,
  useridentity.sessioncontext.sessionissuer.arn  AS role_arn,
  useridentity.sessioncontext.sessionissuer.accountid AS role_owner_account,
  eventsource,
  eventname,
  errorcode,
  errormessage,
  sourceipaddress
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND useridentity.type = 'AssumedRole'
  AND errorcode IN ('AccessDenied', 'UnauthorizedOperation', 'Client.UnauthorizedOperation')
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 18. 외부 계정에서의 크로스 어카운트 AssumeRole
--     (recipientaccountid != 호출자 accountid → 외부 접근)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.accountid                         AS caller_account,
  recipientaccountid                             AS target_account,
  useridentity.arn                               AS caller_arn,
  json_extract_scalar(requestparameters, '$.roleArn')        AS target_role_arn,
  json_extract_scalar(requestparameters, '$.roleSessionName') AS session_name,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'sts.amazonaws.com'
  AND eventname = 'AssumeRole'
  AND useridentity.accountid != recipientaccountid
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 19. VPC·네트워크 인프라 변경 이벤트
--     (VPC 생성/삭제, 라우팅 변경, NAT/IGW 조작)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username                          AS username,
  useridentity.sessioncontext.sessionissuer.arn  AS assumed_role_arn,
  eventname,
  awsregion,
  requestparameters,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'ec2.amazonaws.com'
  AND eventname IN (
    'CreateVpc',              'DeleteVpc',
    'ModifyVpcAttribute',
    'CreateSubnet',           'DeleteSubnet',
    'CreateRouteTable',       'DeleteRouteTable',
    'CreateRoute',            'DeleteRoute',            'ReplaceRoute',
    'AssociateRouteTable',    'DisassociateRouteTable',
    'CreateNatGateway',       'DeleteNatGateway',
    'CreateInternetGateway',  'DeleteInternetGateway',
    'AttachInternetGateway',  'DetachInternetGateway',
    'CreateVpcPeeringConnection', 'DeleteVpcPeeringConnection'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 20. Lambda 함수 생성·코드 변경·삭제 이벤트
--     (무단 코드 배포 또는 백도어 삽입 탐지)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username                          AS username,
  useridentity.sessioncontext.sessionissuer.arn  AS assumed_role_arn,
  eventname,
  json_extract_scalar(requestparameters, '$.functionName') AS function_name,
  json_extract_scalar(requestparameters, '$.runtime')      AS runtime,
  awsregion,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'lambda.amazonaws.com'
  AND (
    eventname LIKE 'CreateFunction%'
    OR eventname LIKE 'UpdateFunctionCode%'
    OR eventname LIKE 'UpdateFunctionConfiguration%'
    OR eventname LIKE 'DeleteFunction%'
    OR eventname LIKE 'AddPermission%'
    OR eventname LIKE 'RemovePermission%'
    OR eventname LIKE 'PutFunctionConcurrency%'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 21. RDS 스냅샷·내보내기 이벤트
--     (DB 데이터 무단 복제·유출 경로 탐지)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username                          AS username,
  useridentity.sessioncontext.sessionissuer.arn  AS assumed_role_arn,
  eventname,
  COALESCE(
    json_extract_scalar(requestparameters, '$.dBSnapshotIdentifier'),
    json_extract_scalar(requestparameters, '$.dBClusterSnapshotIdentifier'),
    json_extract_scalar(requestparameters, '$.exportTaskIdentifier')
  )                                              AS snapshot_or_task_id,
  json_extract_scalar(requestparameters, '$.sourceArn')  AS source_arn,
  json_extract_scalar(requestparameters, '$.s3BucketName') AS export_bucket,
  awsregion,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND eventsource = 'rds.amazonaws.com'
  AND eventname IN (
    'CreateDBSnapshot',           'DeleteDBSnapshot',
    'CopyDBSnapshot',             'RestoreDBInstanceFromDBSnapshot',
    'CreateDBClusterSnapshot',    'DeleteDBClusterSnapshot',
    'CopyDBClusterSnapshot',      'RestoreDBClusterFromSnapshot',
    'StartExportTask',            'CancelExportTask',
    'ModifyDBSnapshotAttribute'
  )
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 22. 업무 시간 외 API 호출 탐지 (UTC 00:00–08:00)
--     (야간·주말 이상 활동 — 내부자 위협 또는 침해 지표)
-- -------------------------------------------------------------
SELECT
  eventtime,
  hour(date_parse(eventtime, '%Y-%m-%dT%H:%i:%sZ')) AS utc_hour,
  useridentity.type                                  AS identity_type,
  useridentity.username                              AS username,
  useridentity.sessioncontext.sessionissuer.arn      AS assumed_role_arn,
  eventsource,
  eventname,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND readonly = 'false'   -- 쓰기 작업만 필터
  AND hour(date_parse(eventtime, '%Y-%m-%dT%H:%i:%sZ')) BETWEEN 0 AND 7
ORDER BY eventtime DESC;


-- -------------------------------------------------------------
-- 23. 보안 서비스 비활성화 이벤트
--     (GuardDuty·Config·Inspector·SecurityHub 무력화 탐지)
-- -------------------------------------------------------------
SELECT
  eventtime,
  useridentity.username                          AS username,
  useridentity.sessioncontext.sessionissuer.arn  AS assumed_role_arn,
  eventsource,
  eventname,
  awsregion,
  requestparameters,
  sourceipaddress,
  errorcode
FROM aws_logs.cloudtrail
WHERE dt BETWEEN '2026/04/01' AND '2026/04/04'
  AND (
    -- GuardDuty 비활성화
    (eventsource = 'guardduty.amazonaws.com'
     AND eventname IN (
       'DeleteDetector', 'DisassociateFromMasterAccount',
       'DisassociateFromAdministratorAccount',
       'DeleteMembers',  'StopMonitoringMembers',
       'DisableOrganizationAdminAccount'
     ))
    OR
    -- AWS Config 비활성화
    (eventsource = 'config.amazonaws.com'
     AND eventname IN (
       'DeleteConfigurationRecorder',
       'StopConfigurationRecorder',
       'DeleteDeliveryChannel',
       'DeleteConfigRule'
     ))
    OR
    -- Inspector v2 비활성화
    (eventsource = 'inspector2.amazonaws.com'
     AND eventname IN ('Disable', 'DisassociateMember'))
    OR
    -- Security Hub 비활성화
    (eventsource = 'securityhub.amazonaws.com'
     AND eventname IN (
       'DisableSecurityHub', 'DeleteMembers',
       'DisassociateMembers', 'DisableImportFindingsForProduct'
     ))
  )
ORDER BY eventtime DESC;
