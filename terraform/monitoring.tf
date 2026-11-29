# =============================================================================
# Task 16: Production Observability Stack (Prometheus, Loki, Grafana) on ECS
# FinOps Alignment:
#   - enable_monitoring toggle for zero-cost pause when idle
#   - 100% FARGATE_SPOT execution (~70% compute savings for non-critical tier)
#   - 7-day CloudWatch & Loki/Prometheus retention matching Task 15 governance
# =============================================================================

# 1. CloudWatch Log Group for Monitoring Containers (7-day FinOps retention)
resource "aws_cloudwatch_log_group" "monitoring" {
  count             = var.enable_monitoring ? 1 : 0
  name              = "/ecs/${var.project_name}-monitoring"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.project_name}-monitoring-logs"
  }
}

# 2. Security Group for Monitoring Stack (Grafana, Prometheus, Loki)
resource "aws_security_group" "monitoring" {
  count       = var.enable_monitoring ? 1 : 0
  name        = "${var.project_name}-monitoring-sg"
  description = "Allows Grafana from ALB and internal Prometheus/Loki traffic within VPC"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Grafana UI from ALB"
    from_port       = 3000
    to_port         = 3000
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  ingress {
    description = "Prometheus & Loki internal VPC access"
    from_port   = 3100
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Allow outbound to AWS APIs, VPC Endpoints, and exporters"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-monitoring-sg"
  }
}

# 3. ALB Target Group & Listener for Grafana (Port 3000)
resource "aws_lb_target_group" "grafana" {
  count                = var.enable_monitoring ? 1 : 0
  name                 = "${var.project_name}-tg-grafana"
  port                 = 3000
  protocol             = "HTTP"
  vpc_id               = aws_vpc.main.id
  target_type          = "ip"
  deregistration_delay = var.deregistration_delay

  health_check {
    enabled             = true
    path                = "/api/health"
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.project_name}-tg-grafana"
  }
}

resource "aws_lb_listener" "grafana" {
  count             = var.enable_monitoring ? 1 : 0
  load_balancer_arn = aws_lb.main.arn
  port              = 3000
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.grafana[0].arn
  }

  tags = {
    Name = "${var.project_name}-grafana-listener"
  }
}

# 5. IAM Policy for CloudWatch Metrics Export (YACE) & SNS Alert Publishing
resource "aws_iam_policy" "monitoring_observability" {
  count       = var.enable_monitoring ? 1 : 0
  name        = "${var.project_name}-monitoring-observability-policy"
  description = "Allows YACE CloudWatch metric scraping and SNS alert publishing"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "cloudwatch:GetMetricData",
          "cloudwatch:ListMetrics",
          "tag:GetResources",
          "logs:DescribeLogStreams",
          "logs:FilterLogEvents"
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = aws_sns_topic.budget_alerts.arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "monitoring_observability" {
  count      = var.enable_monitoring ? 1 : 0
  role       = aws_iam_role.ecs_task.name
  policy_arn = aws_iam_policy.monitoring_observability[0].arn
}

# 6. ECS Task Definition for PLG Stack (Lean 512 CPU / 1024 MB for FinOps)
resource "aws_ecs_task_definition" "monitoring" {
  count                    = var.enable_monitoring ? 1 : 0
  family                   = "${var.project_name}-monitoring"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.monitoring_cpu
  memory                   = var.monitoring_memory
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name       = "yace"
      image      = "ghcr.io/nerdswords/yet-another-cloudwatch-exporter:v0.60.0"
      essential  = false
      entryPoint = ["sh", "-c"]
      command = [
        "wget -qO /tmp/config.yml https://raw.githubusercontent.com/gourobdas0103/frappe-crm-devops-internship/task16-gourobdas0103/monitoring/yace/config.yml && exec yace -config.file=/tmp/config.yml -listen-address=:5000"
      ]
      environment = [
        { name = "AWS_REGION", value = var.aws_region }
      ]
      portMappings = [
        { containerPort = 5000, hostPort = 5000, protocol = "tcp" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.monitoring[0].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "yace"
        }
      }
    },
    {
      name       = "cw-to-loki"
      image      = "python:3.12-alpine"
      essential  = false
      entryPoint = ["sh", "-c"]
      command = [
        "pip install -q boto3 && python -u -c \"import boto3,json,time,urllib.request; logs=boto3.client('logs',region_name='${var.aws_region}'); since=int((time.time()-900)*1000)\nwhile True:\n now=int(time.time()*1000)\n for g,svc in [('/ecs/${var.project_name}','frappe-crm'),('/ecs/${var.project_name}-monitoring','monitoring')]:\n  try:\n   evs=logs.filter_log_events(logGroupName=g,startTime=since,limit=50).get('events',[])\n   if evs:\n    vals=[[str(e['timestamp']*1000000),e['message']] for e in evs]\n    body=json.dumps({'streams':[{'stream':{'project':'${var.project_name}','environment':'${var.environment}','cluster':'${var.project_name}-cluster','service':svc},'values':vals}]}).encode()\n    req=urllib.request.Request('http://localhost:3100/loki/api/v1/push',data=body,headers={'Content-Type':'application/json'})\n    urllib.request.urlopen(req,timeout=5)\n  except Exception: pass\n since=now\n time.sleep(20)\""
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.monitoring[0].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "cw-to-loki"
        }
      }
    },
    {
      name       = "prometheus"
      image      = "prom/prometheus:v2.54.1"
      essential  = true
      entryPoint = ["sh", "-c"]
      command = [
        "wget -qO /etc/prometheus/prometheus.yml https://raw.githubusercontent.com/gourobdas0103/frappe-crm-devops-internship/task16-gourobdas0103/monitoring/prometheus/prometheus.yml && sed -i 's|yace:5000|localhost:5000|g' /etc/prometheus/prometheus.yml && wget -qO /etc/prometheus/alert-rules.yml https://raw.githubusercontent.com/gourobdas0103/frappe-crm-devops-internship/task16-gourobdas0103/monitoring/prometheus/alert-rules.yml && exec /bin/prometheus --config.file=/etc/prometheus/prometheus.yml --storage.tsdb.path=/prometheus --storage.tsdb.retention.time=7d"
      ]
      portMappings = [
        { containerPort = 9090, hostPort = 9090, protocol = "tcp" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.monitoring[0].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "prometheus"
        }
      }
    },
    {
      name      = "loki"
      image     = "grafana/loki:3.1.1"
      essential = true
      portMappings = [
        { containerPort = 3100, hostPort = 3100, protocol = "tcp" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.monitoring[0].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "loki"
        }
      }
    },
    {
      name       = "grafana"
      image      = "grafana/grafana:11.2.0"
      essential  = true
      entryPoint = ["sh", "-c"]
      command = [
        "mkdir -p /etc/grafana/provisioning/datasources /etc/grafana/provisioning/dashboards/json /etc/grafana/provisioning/alerting && wget -qO /etc/grafana/provisioning/datasources/datasources.yml https://raw.githubusercontent.com/gourobdas0103/frappe-crm-devops-internship/task16-gourobdas0103/monitoring/grafana/provisioning/datasources/datasources.yml && sed -i 's|http://prometheus:9090|http://localhost:9090|g; s|http://loki:3100|http://localhost:3100|g' /etc/grafana/provisioning/datasources/datasources.yml && wget -qO /etc/grafana/provisioning/dashboards/dashboards.yml https://raw.githubusercontent.com/gourobdas0103/frappe-crm-devops-internship/task16-gourobdas0103/monitoring/grafana/provisioning/dashboards/dashboards.yml && for f in frappe-crm-home-overview.json frappe-crm-ecs-alb-overview.json frappe-crm-data-tier-health.json frappe-crm-logs-explorer.json frappe-crm-finops-spot-efficiency.json; do wget -qO /etc/grafana/provisioning/dashboards/json/$f https://raw.githubusercontent.com/gourobdas0103/frappe-crm-devops-internship/task16-gourobdas0103/monitoring/grafana/provisioning/dashboards/json/$f; done && for a in contactpoints.yml policies.yml alertrules.yml; do wget -qO /etc/grafana/provisioning/alerting/$a https://raw.githubusercontent.com/gourobdas0103/frappe-crm-devops-internship/task16-gourobdas0103/monitoring/grafana/provisioning/alerting/$a; done && exec /run.sh"
      ]
      portMappings = [
        { containerPort = 3000, hostPort = 3000, protocol = "tcp" }
      ]
      environment = [
        { name = "AWS_REGION", value = var.aws_region },
        { name = "AWS_SDK_LOAD_CONFIG", value = "true" },
        { name = "GF_USERS_ALLOW_SIGN_UP", value = "false" },
        { name = "GF_UNIFIED_ALERTING_ENABLED", value = "true" },
        { name = "GF_DASHBOARDS_DEFAULT_HOME_DASHBOARD_PATH", value = "/etc/grafana/provisioning/dashboards/json/frappe-crm-home-overview.json" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.monitoring[0].name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "grafana"
        }
      }
      healthCheck = {
        command     = ["CMD-SHELL", "wget -qO- http://localhost:3000/api/health || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 45
      }
    }
  ])

  tags = {
    Name = "${var.project_name}-monitoring-task-def"
  }
}

# 7. ECS Service for PLG Stack (100% FARGATE_SPOT for FinOps Cost Optimization)
resource "aws_ecs_service" "monitoring" {
  count           = var.enable_monitoring ? 1 : 0
  name            = "${var.project_name}-monitoring-service"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.monitoring[0].arn
  desired_count   = 1

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 1
    base              = 1
  }

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.monitoring[0].id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.grafana[0].arn
    container_name   = "grafana"
    container_port   = 3000
  }

  depends_on = [aws_lb_listener.grafana]

  tags = {
    Name = "${var.project_name}-monitoring-service"
  }
}
