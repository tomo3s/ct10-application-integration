variable "project_name" {
  type    = string
  default = "ct10-sales-report"
}

variable "aws_region" {
  type    = string
  default = "ap-northeast-1"
}

variable "sender_email" {
  type        = string
  description = "Verified SES sender email address"
  sensitive   = true
}

variable "recipient_email" {
  type        = string
  description = "Verified SES recipient email address"
  sensitive   = true
}