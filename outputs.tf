output "bucket_name" {
  value = aws_s3_bucket.this.id
}

output "input_object_key" {
  value = aws_s3_object.sales_csv.key
}

output "report_object_key" {
  value = local.report_key
}

output "main_queue_name" {
  value = aws_sqs_queue.main.name
}

output "dlq_name" {
  value = aws_sqs_queue.dlq.name
}

output "state_machine_name" {
  value = aws_sfn_state_machine.this.name
}

output "scheduler_name" {
  value = aws_scheduler_schedule.monthly.name
}