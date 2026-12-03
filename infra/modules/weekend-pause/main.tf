data "aws_partition" "current" {}

locals {
  # Two weekends remain before judging ends on 15 December 2026. These
  # schedules have no invocations after that date.
  judging_end_utc = "2026-12-15T16:00:00Z"
  timezone        = "America/New_York"
  instance_arn    = "arn:${data.aws_partition.current.partition}:ec2:${var.region}:${var.account_id}:instance/${var.instance_id}"

  schedules = {
    stop_ec2 = {
      expression = "cron(0 0 ? * SAT *)"
      target_arn = "arn:${data.aws_partition.current.partition}:scheduler:::aws-sdk:ec2:stopInstances"
      input      = { InstanceIds = [var.instance_id] }
    }
    stop_rds = {
      expression = "cron(5 0 ? * SAT *)"
      target_arn = "arn:${data.aws_partition.current.partition}:scheduler:::aws-sdk:rds:stopDBInstance"
      input      = { DbInstanceIdentifier = var.db_identifier }
    }
    start_rds = {
      expression = "cron(0 0 ? * MON *)"
      target_arn = "arn:${data.aws_partition.current.partition}:scheduler:::aws-sdk:rds:startDBInstance"
      input      = { DbInstanceIdentifier = var.db_identifier }
    }
    start_ec2 = {
      expression = "cron(0 1 ? * MON *)"
      target_arn = "arn:${data.aws_partition.current.partition}:scheduler:::aws-sdk:ec2:startInstances"
      input      = { InstanceIds = [var.instance_id] }
    }
  }
}

resource "aws_scheduler_schedule_group" "weekend" {
  name = "${var.name}-weekend-pause"
}

data "aws_iam_policy_document" "scheduler_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [aws_scheduler_schedule_group.weekend.arn]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name               = "${var.name}-weekend-pause"
  assume_role_policy = data.aws_iam_policy_document.scheduler_trust.json
}

data "aws_iam_policy_document" "scheduler" {
  statement {
    sid       = "ControlFinSigEC2Only"
    actions   = ["ec2:StopInstances", "ec2:StartInstances"]
    resources = [local.instance_arn]
  }
  statement {
    sid       = "ControlFinSigRDSOnly"
    actions   = ["rds:StopDBInstance", "rds:StartDBInstance"]
    resources = [var.db_arn]
  }
}

resource "aws_iam_role_policy" "scheduler" {
  name   = "${var.name}-weekend-pause"
  role   = aws_iam_role.scheduler.id
  policy = data.aws_iam_policy_document.scheduler.json
}

resource "aws_scheduler_schedule" "weekend" {
  for_each = local.schedules

  name                         = "${var.name}-${replace(each.key, "_", "-")}"
  group_name                   = aws_scheduler_schedule_group.weekend.name
  schedule_expression          = each.value.expression
  schedule_expression_timezone = local.timezone
  end_date                     = local.judging_end_utc

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = each.value.target_arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode(each.value.input)

    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 3
    }
  }

  depends_on = [aws_iam_role_policy.scheduler]
}
