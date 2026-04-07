-- 이 쿼리는 Table 생성 후 검증을 위한 쿼리입니다.
-- Text + Non-Hive + Daily partitioning 옵션으로 예시 작성하였으니 참고 부탁드립니다.

select * from aws_logs.vpc_flow
where dt = '2026/04/04'
limit 5;