# 스타터 인프라

Athena 실습에 필요한 기본 인프라를 자동으로 구성한다.

> S3 버킷 생성, ALB 액세스 로그 설정, VPC Flow Logs 설정은 콘솔에서 직접 진행한다.
> 이 템플릿은 VPC / EC2 / ALB만 생성한다.

---

## 생성되는 리소스

```
VPC (10.0.0.0/16)
├── 퍼블릭 서브넷 1a (10.0.1.0/24)
├── 퍼블릭 서브넷 1b (10.0.2.0/24)
└── Internet Gateway

EC2 (Amazon Linux 2023, t3.micro, Apache)
├── /                  → 200 OK
├── /api/health        → 200 OK (JSON)
├── /api/users         → 200 OK (JSON)
├── /missing           → 404 Not Found
└── /cgi-bin/error.sh  → 500 Internal Server Error

ALB (internet-facing)
└── HTTP 80 → EC2 포워딩
```

**EC2 접속**: SSM Session Manager 사용 (키페어 불필요)

---

## 배포

```bash
aws cloudformation deploy \
  --template-file template.yaml \
  --stack-name athena-lab \
  --capabilities CAPABILITY_NAMED_IAM \
  --region ap-northeast-2
```

배포 완료까지 약 3~5분 소요.

---

## 배포 후: DDL 수정에 필요한 값 확인

```bash
aws cloudformation describe-stacks \
  --stack-name athena-lab \
  --query 'Stacks[0].Outputs' \
  --output table
```

`sql/alb/ddl.sql`과 `sql/vpcflow/ddl.sql`에서 교체:

```
my-log-bucket  → 직접 만든 버킷 이름
123456789012   → 출력값 AccountId
us-east-1      → 출력값 Region
```

---

## 트래픽 생성

ALB DNS 이름을 확인한다.

```bash
ALB=$(aws cloudformation describe-stacks \
  --stack-name athena-lab \
  --query 'Stacks[0].Outputs[?OutputKey==`ALBDNSName`].OutputValue' \
  --output text)
echo $ALB
```

다양한 HTTP 응답 코드를 만들어 로그를 쌓는다.

```bash
# 200 OK — 기본 페이지
for i in $(seq 1 20); do curl -s http://$ALB/ > /dev/null; done

# 200 OK — API 경로
for i in $(seq 1 10); do curl -s http://$ALB/api/health > /dev/null; done
for i in $(seq 1 10); do curl -s http://$ALB/api/users > /dev/null; done

# 404 Not Found
for i in $(seq 1 10); do curl -s http://$ALB/missing > /dev/null; done
for i in $(seq 1 5); do curl -s http://$ALB/admin > /dev/null; done

# 500 Internal Server Error
for i in $(seq 1 5); do curl -s http://$ALB/cgi-bin/error.sh > /dev/null; done
```

ALB 로그는 **최소 5분 후** S3에 적재된다 (ALB의 로그 전송 주기).
VPC Flow 로그는 **약 10분 후** 적재된다.

---

## 스택 삭제

실습 후 비용이 발생하지 않도록 삭제한다.

```bash
# S3 버킷 안의 객체를 먼저 비워야 스택 삭제 가능
aws s3 rm s3://<버킷이름> --recursive

aws cloudformation delete-stack --stack-name athena-lab
```
