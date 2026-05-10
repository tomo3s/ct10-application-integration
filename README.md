# CloudTech Task10 - Application Integration

## 概要

AWS上で月次売上レポート作成ワークフローを自動化しました。

S3に配置した売上CSVをもとに、
Step FunctionsとLambdaで集計・レポート作成を行い、
SQSを利用した非同期処理でSESメール送信を実施します。

また、メール送信失敗時にはDLQへメッセージを移動し、
後から確認・再処理可能な構成としています。

---

## 使用サービス

- Amazon S3
- AWS Lambda
- AWS Step Functions
- Amazon SQS
- Amazon SQS DLQ
- Amazon EventBridge Scheduler
- Amazon SES
- Terraform

---

## 処理概要

```text
S3
→ Step Functions
→ Aggregate Lambda
→ Report Lambda
→ SQS
→ Mail Lambda
→ SES