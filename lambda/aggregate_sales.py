import boto3
import csv
import io
from collections import defaultdict

s3 = boto3.client("s3")


def lambda_handler(event, context):
    bucket = event["bucket"]
    key = event["key"]

    response = s3.get_object(Bucket=bucket, Key=key)
    csv_text = response["Body"].read().decode("utf-8-sig")

    total_sales = 0
    category_sales = defaultdict(int)
    daily_sales = defaultdict(int)
    product_sales = defaultdict(int)

    reader = csv.DictReader(io.StringIO(csv_text))

    for row in reader:
        total_price = int(row["total_price"])

        total_sales += total_price
        category_sales[row["category"]] += total_price
        daily_sales[row["date"]] += total_price
        product_sales[row["product_name"]] += total_price

    top_products = sorted(
        product_sales.items(),
        key=lambda item: item[1],
        reverse=True
    )[:3]

    return {
        "month": "2024-01",
        "total_sales": total_sales,
        "category_sales": dict(category_sales),
        "daily_sales": dict(sorted(daily_sales.items())),
        "top_products": [
            {
                "name": name,
                "sales": sales
            }
            for name, sales in top_products
        ]
    }