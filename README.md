# Athena로 AWS 로그 분석하기

AWS에서 발생하는 로그는 S3에 쌓인다. Athena는 이 로그를 SQL로 직접 조회할 수 있게 해주는 서비스다. 서버 없이, 데이터를 이동시키지 않고 S3에서 바로 쿼리할 수 있다.

이 예제에서는 실무에서 가장 자주 분석하는 세 가지 로그를 다룬다.

| 로그 | 용도 | SerDe |
|------|------|-------|
| CloudTrail | API 호출 감사, 보안 이벤트 추적 | JsonSerDe |
| ALB Access Log | HTTP 요청/응답 분석, 에러 추적 | RegexSerDe |
| VPC Flow Log | 네트워크 트래픽 분석, 차단 탐지 | LazySimpleSerDe |

---

## 아키텍처

```
AWS 서비스  →  S3 (로그 저장)  →  Glue Data Catalog (테이블 메타데이터)
                                         ↑
                               Athena (CREATE TABLE 시 자동 등록)
                                         ↓
                               Athena 쿼리 결과  →  S3 (결과 저장)
```

Athena에서 `CREATE EXTERNAL TABLE`을 실행하면 Glue Data Catalog에 테이블이 등록된다. 즉 Athena 테이블 = Glue 테이블이고 같은 것이다.

---

## 사전 준비

### 1. S3 버킷 두 개 준비

| 버킷 | 용도 |
|------|------|
| `my-log-bucket` | 로그 원본 저장 |
| `my-athena-results-bucket` | Athena 쿼리 결과 저장 |

두 버킷 모두 Athena와 **같은 리전**이어야 한다.

### 2. Athena 쿼리 결과 버킷 설정

Athena 콘솔 → Settings → Query result location:
```
s3://my-athena-results-bucket/
```

### 3. IAM 권한

Athena를 사용하는 주체(IAM User, EC2 Instance Role, Lambda Role 등)에 아래 권한이 필요하다.

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "athena:StartQueryExecution",
        "athena:GetQueryExecution",
        "athena:GetQueryResults",
        "athena:StopQueryExecution",
        "athena:GetWorkGroup"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:GetBucketLocation",
        "s3:GetObject",
        "s3:ListBucket",
        "s3:PutObject"
      ],
      "Resource": [
        "arn:aws:s3:::my-log-bucket",
        "arn:aws:s3:::my-log-bucket/*",
        "arn:aws:s3:::my-athena-results-bucket",
        "arn:aws:s3:::my-athena-results-bucket/*"
      ]
    },
    {
      "Effect": "Allow",
      "Action": [
        "glue:GetDatabase",
        "glue:GetTable",
        "glue:GetTables",
        "glue:GetPartition",
        "glue:GetPartitions",
        "glue:CreateDatabase",
        "glue:CreateTable"
      ],
      "Resource": "*"
    }
  ]
}
```

> `s3:GetBucketLocation`을 빠뜨리면 쿼리 실행 시 Access Denied가 발생한다. 데이터 버킷과 결과 버킷 **둘 다** 필요하다.

---

## 샘플 데이터 구조

```
sample-data/
├── cloudtrail/
│   └── sample.json          # CloudTrail Records 배열 형식 JSON
├── alb/
│   └── sample.log           # ALB Access Log 공백 구분 텍스트
└── vpc-flow/
    └── sample.log           # VPC Flow Log 공백 구분 텍스트 (헤더 포함)
```

S3에 올릴 경로:
```
s3://my-log-bucket/
├── cloudtrail/AWSLogs/123456789012/CloudTrail/us-east-1/2026/04/04/
├── alb/AWSLogs/123456789012/elasticloadbalancing/us-east-1/2026/04/04/
└── vpc-flow/AWSLogs/123456789012/vpcflowlogs/us-east-1/2026/04/04/
```

업로드 명령:
```bash
aws s3 cp sample-data/cloudtrail/sample.json \
  s3://my-log-bucket/cloudtrail/AWSLogs/123456789012/CloudTrail/us-east-1/2026/04/04/

aws s3 cp sample-data/alb/sample.log \
  s3://my-log-bucket/alb/AWSLogs/123456789012/elasticloadbalancing/us-east-1/2026/04/04/

aws s3 cp sample-data/vpc-flow/sample.log \
  s3://my-log-bucket/vpc-flow/AWSLogs/123456789012/vpcflowlogs/us-east-1/2026/04/04/
```

---

## 실습 순서

```
sql/00-setup.sql    →  데이터베이스 생성
sql/01-cloudtrail.sql  →  CloudTrail 테이블 + 쿼리
sql/02-alb.sql         →  ALB 테이블 + 쿼리
sql/03-vpc-flow.sql    →  VPC Flow 테이블 + 쿼리
```

각 SQL 파일은 위에서 아래로 순서대로 실행한다. 파일 안에 주석으로 설명이 달려 있다.

---

## 핵심 개념 요약

### SerDe가 뭔데?

SerDe(Serializer/Deserializer)는 S3의 텍스트 파일을 Athena가 읽을 수 있는 행/컬럼 구조로 변환하는 역할을 한다. 로그 포맷에 맞는 SerDe를 선택해야 한다.

| 포맷 | SerDe | 특징 |
|------|-------|------|
| JSON | `org.apache.hive.hcatalog.data.JsonSerDe` | 중첩 구조(STRUCT, ARRAY) 지원 |
| 정규식 | `org.apache.hadoop.hive.serde2.RegexSerDe` | 복잡한 텍스트 포맷 파싱 |
| 공백/탭 구분 | `org.apache.hadoop.hive.serde2.lazy.LazySimpleSerDe` | 단순 구분자 텍스트 |

**SerDe 불일치 시 쿼리는 성공하지만 모든 값이 NULL로 나온다.** 에러가 없으니 원인을 찾기 어렵다. 테이블 생성 후 `SELECT * LIMIT 5`로 반드시 확인할 것.

### Partition Projection이 뭔데?

일반적인 Athena 파티션은 `MSCK REPAIR TABLE`로 새 파티션을 등록해야 한다. Partition Projection은 S3 경로 패턴을 테이블 속성으로 등록해두면 새 날짜 데이터가 올라와도 자동으로 인식한다.

- `MSCK REPAIR TABLE` 불필요 (오히려 실행하면 에러남)
- `SHOW PARTITIONS`가 비어있어도 정상
- WHERE 절로 날짜 범위를 지정하면 해당 S3 경로만 스캔

---

## 자주 하는 실수

| 실수 | 증상 | 해결 |
|------|------|------|
| SerDe 불일치 | 쿼리 성공인데 전부 NULL | SerDe 클래스 확인, `SELECT * LIMIT 5` |
| `s3:GetBucketLocation` 누락 | Access Denied | IAM 정책에 추가 |
| LOCATION 끝 슬래시 누락 | 데이터 못 읽음 | `s3://bucket/prefix/` 형식 유지 |
| Partition Projection 쓰면서 `MSCK REPAIR TABLE` 실행 | 에러 | 실행하지 말 것 |
| 결과 버킷이 다른 리전 | 에러 | 같은 리전 버킷 사용 |
| 예약어 컬럼명 (`end`, `start`, `date`) | 파싱 에러 | 백틱으로 감싸기 `` `end` `` |
