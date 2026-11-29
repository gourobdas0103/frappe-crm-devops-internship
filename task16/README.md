# Task 16: Production Observability Stack (Prometheus, Grafana & Loki)

**Candidate:** Gourob Das (`gourobdas0103`)  
**Target AWS Region:** `ap-south-1` (Asia Pacific - Mumbai)  
**AWS Account ID:** `394123064953`  
**Branch:** `task16-gourobdas0103` (branched from `task15-gourobdas0103`)  
**Baseline:** Task 14 (ECS Fargate Blue-Green) + Task 15 (FinOps Cost Optimization)

### Live Production Endpoints (AWS `ap-south-1`)
- **Frappe CRM Application (ALB Port 80):** `http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com`
- **Blue-Green Test Listener (ALB Port 8080):** `http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com:8080`
- **Grafana Observability Home (ALB Port 3000):** `http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com:3000`

---

## 1. Application & Observability Architecture Flowchart

![Frappe CRM Task 16 PLG Architecture](images/plg-architecture-flow.jpg)

```mermaid
flowchart LR
    subgraph AWS_VPC["AWS VPC (10.0.0.0/16 - ap-south-1)"]
        ALB["ALB (frappe-crm-alb)\nPorts 80 / 8080 / 3000"]
        subgraph Private_Subnets["Private Subnets (ECS Fargate)"]
            CRM["Frappe CRM Tasks\n(Base 1 FARGATE + 80% FARGATE_SPOT)"]
            PLG["PLG Monitoring Task\n(100% FARGATE_SPOT, 0.5 vCPU / 1 GB)"]
            YACE["YACE :5000\n(CloudWatch Exporter)"]
            CWL["CW-to-Loki Shipper\n(FilterLogEvents -> Loki)"]
            PROM["Prometheus :9090\n(30s-60s scrape, 7d TSDB)"]
            LOKI["Grafana Loki :3100\n(168h / 7d Compactor)"]
            GRAF["Grafana :3000\n(5 Dashboards + Home Page)"]
        end
        RDS["RDS MariaDB 10.11\n(db.t4g.micro)"]
        REDIS["ElastiCache Redis 7.0\n(cache.t4g.micro)"]
    end

    CW["AWS CloudWatch\n(Metrics & 7-day Logs)"]
    SNS["AWS SNS\n(frappe-crm-budget-alerts)"]

    CRM --> CW
    ALB --> CW
    RDS --> CW
    REDIS --> CW
    CW --> YACE --> PROM
    CW --> CWL --> LOKI
    PROM --> GRAF
    LOKI --> GRAF
    PROM -->|9 Alert Rules| SNS
    ALB -->|:3000| GRAF
```

---

## 2. Observability & FinOps Workflow Pipeline

![Task 16 Observability and FinOps Workflow Pipeline](images/monitoring-workflow-pipeline.jpg)

```mermaid
flowchart LR
    S1["1. Collect\nPrometheus 30s-60s\nYACE CloudWatch\nPromtail / CW-to-Loki"]
    S2["2. Store & FinOps\n7d Prometheus TSDB\n168h Loki Compactor\n100% Fargate Spot"]
    S3["3. Alert & Govern\n9 Alert Rules\nAWS SNS & $50 Budget\n7d CloudWatch Logs"]
    S4["4. Visualize\n5 Grafana Dashboards\nHome Page Overview\nPromQL & LogQL"]

    S1 --> S2 --> S3 --> S4
```

---

## 3. Key Features & What We Built

| Component | Purpose | FinOps & Enterprise Best Practices | Source File |
| :--- | :--- | :--- | :--- |
| **Prometheus** | Metrics scraping & alert evaluation | `30s`–`60s` scrape interval, `7d` TSDB retention, `NaN`-safe PromQL | [`monitoring/prometheus/prometheus.yml`](../monitoring/prometheus/prometheus.yml) |
| **Alert Rules** | 9 production & FinOps alerts | HTTP 5XX, ALB target down, ECS CPU/Mem > 85%, Spot warning, RDS/Redis saturation | [`monitoring/prometheus/alert-rules.yml`](../monitoring/prometheus/alert-rules.yml) |
| **YACE Exporter** | AWS CloudWatch → Prometheus bridge | `60s` polling, `300s` window for ALB, ECS, RDS, ElastiCache | [`monitoring/yace/config.yml`](../monitoring/yace/config.yml) |
| **Grafana Loki** | Centralized log aggregation | `v13` TSDB schema, `168h` (7d) compactor retention matching Task 15 | [`monitoring/loki/loki-config.yml`](../monitoring/loki/loki-config.yml) |
| **Log Shippers** | Container & CloudWatch log ingestion | Promtail (local Docker), CW-to-Loki (ECS live), FireLens/Fluent Bit config | [`monitoring/loki/promtail-config.yml`](../monitoring/loki/promtail-config.yml), [`fluent-bit.conf`](../monitoring/loki/fluent-bit.conf) |
| **Grafana** | 5 Dashboards-as-Code + Home Page | Auto-provisioned Prometheus & Loki datasources + 5 JSON dashboards | [`monitoring/grafana/provisioning/`](../monitoring/grafana/provisioning/) |
| **Local Stack** | One-command local PLG verification | Runs Prometheus, Loki, Promtail, Grafana, MySQL & Redis exporters | [`monitoring/docker-compose.monitoring.yml`](../monitoring/docker-compose.monitoring.yml) |
| **Terraform IaC** | AWS ECS `FARGATE_SPOT` deployment | `enable_monitoring` toggle, ALB `:3000`, PrivateLink VPCE SG, `default_tags` | [`terraform/monitoring.tf`](../terraform/monitoring.tf) |
| **Email Alerts** | Grafana → AWS SNS → `gourobdas0103@gmail.com` | Unified Alerting contact point (`aws-sns-email`), policy & 4 alert rules | [`monitoring/grafana/provisioning/alerting/`](../monitoring/grafana/provisioning/alerting/) |
| **CI/CD Checks** | Automated config & dashboard lint | Validates `terraform fmt`, `docker compose config`, and all JSON dashboards | [`.github/workflows/deploy-ecs-bluegreen.yml`](../.github/workflows/deploy-ecs-bluegreen.yml) |

### 5 Provisioned Grafana Dashboards
1. **Frappe CRM — Production Observability Home** (`frappe-crm-home-overview.json`) — Default Grafana Home Page combining ECS services, ALB healthy targets, RPS, CPU %, RDS connections, `$50` FinOps budget, resource charts, and live Loki logs.
2. **Frappe CRM — ECS Fargate & ALB Overview** (`frappe-crm-ecs-alb-overview.json`) — RPS, 2XX/4XX/5XX, p95/p99 latency, running tasks, CPU/Memory vs auto-scaling targets (70% / 80%).
3. **Frappe CRM — Data Tier Health (RDS & Redis)** (`frappe-crm-data-tier-health.json`) — MariaDB connections, `gp3` free storage, Read/Write IOPS, Redis hit rate & memory usage.
4. **Frappe CRM — Centralized Logs Explorer (Loki)** (`frappe-crm-logs-explorer.json`) — Error/warning counts, log ingestion rate by service, and live LogQL tail.
5. **Frappe CRM — FinOps & Spot Efficiency** (`frappe-crm-finops-spot-efficiency.json`) — `$50/mo` budget cap, Base 1 On-Demand vs `FARGATE_SPOT` share, and `7d` retention compliance.

---

## 4. Working Monitoring Tools Setup & Code Reference

### A. Quick Start — Local Docker Compose PLG Stack
```powershell
# Start Prometheus (:9090), Loki (:3100), Promtail, Grafana (:3000), & Exporters
docker compose -f monitoring/docker-compose.monitoring.yml up -d

# Verify containers
docker compose -f monitoring/docker-compose.monitoring.yml ps

# Tear down when finished
docker compose -f monitoring/docker-compose.monitoring.yml down
```
- **Prometheus:** `http://localhost:9090` (`/targets`, `/graph`, `/alerts`)
- **Loki:** `http://localhost:3100/ready`
- **Grafana:** `http://localhost:3000` (Default: `admin` / `admin`)

### B. Deploy to AWS ECS Fargate (`ap-south-1`)
```powershell
cd terraform
terraform fmt -check
terraform validate
terraform plan
terraform apply -auto-approve
```
To pause AWS monitoring at `$0/hr` compute cost, set `enable_monitoring = false` in `terraform.tfvars` and run `terraform apply`.

### C. Key Configuration Code Snippets

#### 1. Prometheus Scrape & Retention (`monitoring/prometheus/prometheus.yml`)
```yaml
global:
  scrape_interval: 30s
  evaluation_interval: 30s
  scrape_timeout: 10s
  external_labels:
    project: "frappe-crm"
    environment: "prod"
    region: "ap-south-1"
    cost_center: "DevOps-FinOps"

rule_files:
  - /etc/prometheus/alert-rules.yml

scrape_configs:
  - job_name: "prometheus"
    scrape_interval: 60s
    static_configs:
      - targets: ["localhost:9090"]
  - job_name: "frappe-crm"
    metrics_path: "/api/method/frappe.ping"
    static_configs:
      - targets: ["frappe:8000"]
  - job_name: "mysqld-exporter"
    static_configs:
      - targets: ["mysqld-exporter:9104"]
  - job_name: "redis-exporter"
    static_configs:
      - targets: ["redis-exporter:9121"]
  - job_name: "aws-cloudwatch-yace"
    scrape_interval: 60s
    static_configs:
      - targets: ["yace:5000"]
```

#### 2. Loki 7-Day Compactor Retention (`monitoring/loki/loki-config.yml`)
```yaml
compactor:
  working_directory: /loki/compactor
  compaction_interval: 10m
  retention_enabled: true
  retention_delete_delay: 2h
  retention_delete_worker_count: 150
  delete_request_store: filesystem

limits_config:
  retention_period: 168h
  ingestion_rate_mb: 4
  ingestion_burst_size_mb: 6
```

#### 3. PromQL & LogQL Verification Queries
```promql
# Healthy targets (1 = UP, 0 = DOWN)
up

# Prometheus live HTTP request rate (using 5m window for 60s scrape)
rate(prometheus_http_requests_total[5m])

# Active ECS services (NaN-filtered for CloudWatch YACE)
count(aws_ecs_cpuutilization_average >= 0)

# ALB Request Rate (req/s from 60s CloudWatch Sum)
sum(aws_applicationelb_request_count_sum >= 0) / 60
```
```logql
# All Frappe CRM & Monitoring logs in Loki
{project="frappe-crm"}

# Filter errors & warnings
{project="frappe-crm"} |~ "(?i)(error|exception|traceback|warn)"
```

---

## 5. Verified Live Execution

### AWS Live Grafana Production Observability Home & Loki Logs
![AWS Grafana Production Observability Home and Loki Logs](images/grafana-loki-logs.jpg)
