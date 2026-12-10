locals {
  cluster_name = "EKS_CLOUD"
}

# ---------- Log groups (7-day retention keeps cost down) ----------
resource "aws_cloudwatch_log_group" "eks_cluster" {
  name              = "/aws/eks/${local.cluster_name}/cluster"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "ci_application" {
  name              = "/aws/containerinsights/${local.cluster_name}/application"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "ci_performance" {
  name              = "/aws/containerinsights/${local.cluster_name}/performance"
  retention_in_days = 7
}

# ---------- Container Insights: CloudWatch agent + Fluent Bit ----------
resource "aws_iam_role_policy_attachment" "node_cloudwatch_agent" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
  role       = aws_iam_role.example1.name
}

resource "aws_eks_addon" "cloudwatch_observability" {
  cluster_name = aws_eks_cluster.example.name
  addon_name   = "amazon-cloudwatch-observability"

  depends_on = [
    aws_eks_node_group.example,
    aws_iam_role_policy_attachment.node_cloudwatch_agent,
    aws_cloudwatch_log_group.ci_application,
    aws_cloudwatch_log_group.ci_performance,
  ]
}

# ---------- Email notifications ----------
resource "aws_sns_topic" "alerts" {
  name = "mario-eks-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ---------- Alarms ----------
# A node was terminated: fewer than 2 nodes registered
resource "aws_cloudwatch_metric_alarm" "node_count_low" {
  alarm_name          = "mario-eks-node-count-low"
  alarm_description   = "EKS_CLOUD has fewer than 2 worker nodes"
  namespace           = "ContainerInsights"
  metric_name         = "cluster_node_count"
  dimensions          = { ClusterName = local.cluster_name }
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 2
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# A node is registered but unhealthy (NotReady)
resource "aws_cloudwatch_metric_alarm" "failed_nodes" {
  alarm_name          = "mario-eks-failed-nodes"
  alarm_description   = "At least one worker node is failing its conditions"
  namespace           = "ContainerInsights"
  metric_name         = "cluster_failed_node_count"
  dimensions          = { ClusterName = local.cluster_name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# Fewer than 2 Mario pods running
resource "aws_cloudwatch_metric_alarm" "mario_pods_low" {
  alarm_name         = "mario-running-pods-low"
  alarm_description  = "Fewer than 2 pods are running behind mario-service"
  namespace          = "ContainerInsights"
  metric_name        = "service_number_of_running_pods"
  dimensions = {
    ClusterName = local.cluster_name
    Namespace   = "default"
    Service     = "mario-service"
  }
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 2
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# Node CPU high
resource "aws_cloudwatch_metric_alarm" "node_cpu_high" {
  alarm_name          = "mario-eks-node-cpu-high"
  alarm_description   = "Average node CPU is 80 percent or more"
  namespace           = "ContainerInsights"
  metric_name         = "node_cpu_utilization"
  dimensions          = { ClusterName = local.cluster_name }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# ---------- Dashboard ----------
resource "aws_cloudwatch_dashboard" "mario" {
  dashboard_name = "Mario-EKS"
  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "Worker nodes (total and failed)"
          region = "ap-southeast-1"
          view   = "timeSeries"
          stat   = "Average"
          period = 60
          metrics = [
            ["ContainerInsights", "cluster_node_count", "ClusterName", local.cluster_name],
            ["ContainerInsights", "cluster_failed_node_count", "ClusterName", local.cluster_name]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "Mario pods running"
          region = "ap-southeast-1"
          view   = "timeSeries"
          stat   = "Average"
          period = 60
          metrics = [
            ["ContainerInsights", "service_number_of_running_pods", "ClusterName", local.cluster_name, "Namespace", "default", "Service", "mario-service"]
          ]
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "Node CPU %"
          region = "ap-southeast-1"
          view   = "timeSeries"
          stat   = "Average"
          period = 60
          metrics = [
            ["ContainerInsights", "node_cpu_utilization", "ClusterName", local.cluster_name]
          ]
        }
      },
      {
        type   = "alarm"
        x      = 12
        y      = 6
        width  = 12
        height = 6
        properties = {
          title = "Alarm status"
          alarms = [
            aws_cloudwatch_metric_alarm.node_count_low.arn,
            aws_cloudwatch_metric_alarm.failed_nodes.arn,
            aws_cloudwatch_metric_alarm.mario_pods_low.arn,
            aws_cloudwatch_metric_alarm.node_cpu_high.arn
          ]
        }
      }
    ]
  })
}
