import boto3
import os

s3 = boto3.client("s3")


def yen(amount):
    return f"¥{amount:,}"


def lambda_handler(event, context):
    bucket = os.environ["BUCKET_NAME"]
    report_key = os.environ["REPORT_KEY"]

    total_sales = event["total_sales"]
    category_sales = event["category_sales"]
    daily_sales = event["daily_sales"]
    top_products = event["top_products"]

    report_created_at = "2024-02-01 09:00:00"

    lines = [
        "=====================================",
        "        月次売上レポート",
        "        対象期間: 2024年1月",
        "=====================================",
        "",
        "【総売上】",
        f"  合計金額: {yen(total_sales)}",
        "",
        "【カテゴリ別売上】"
    ]

    for category, amount in category_sales.items():
        lines.append(f"  {category}: {yen(amount)}")

    lines.extend([
        "",
        "【日別売上】"
    ])

    for date, amount in daily_sales.items():
        lines.append(f"  {date}: {yen(amount)}")

    lines.extend([
        "",
        "【トップ3商品】"
    ])

    for index, product in enumerate(top_products, start=1):
        lines.append(f"  {index}. {product['name']}: {yen(product['sales'])}")

    lines.extend([
        "",
        "=====================================",
        f"        レポート作成日時: {report_created_at}",
        "====================================="
    ])

    report_text = "\n".join(lines)

    s3.put_object(
        Bucket=bucket,
        Key=report_key,
        Body=report_text.encode("utf-8"),
        ContentType="text/plain; charset=utf-8"
    )

    return {
        "month": event["month"],
        "report_key": report_key,
        "subject": "月次売上レポート（2024年1月）"
    }