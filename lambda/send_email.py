import boto3
import json
import os

s3 = boto3.client("s3")
ses = boto3.client("ses")


def lambda_handler(event, context):
    bucket = os.environ["BUCKET_NAME"]
    sender_email = os.environ["SENDER_EMAIL"]
    recipient_email = os.environ["RECIPIENT_EMAIL"]

    for record in event["Records"]:
        message_body = json.loads(record["body"])

        report_key = message_body["report_key"]
        subject = message_body["subject"]

        response = s3.get_object(
            Bucket=bucket,
            Key=report_key
        )

        report_text = response["Body"].read().decode("utf-8")

        ses.send_email(
            Source=sender_email,
            Destination={
                "ToAddresses": [
                    recipient_email
                ]
            },
            Message={
                "Subject": {
                    "Data": subject,
                    "Charset": "UTF-8"
                },
                "Body": {
                    "Text": {
                        "Data": report_text,
                        "Charset": "UTF-8"
                    }
                }
            }
        )

    return {
        "status": "ok"
    }