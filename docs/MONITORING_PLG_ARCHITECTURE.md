# Task 16: Production Observability Stack (Prometheus, Loki, Grafana)

**Candidate:** Gourob Das (`gourobdas0103`)  
**Target AWS Region:** `ap-south-1` (Mumbai)  
**AWS Account ID:** `394123064953`  
**Baseline:** Task 14 (ECS Fargate Blue-Green) + Task 15 (FinOps Cost Optimization)

---

## 1. PLG Observability Architecture

```mermaid
flowchart LR
    subgraph AWS_VPC["AWS VPC (10.0.0.0/16 - ap-south-1)"]
        ALB["ALB (frappe-crm-alb)\n80 / 8080 / 3000"]
        subgraph Private_Subnets["Private Subnets (ECS Fargate)"]
            CRM["Frappe CRM Tasks\n(1 FARGATE + 80% FARGATE_SPOT)"]
            FB["FireLens / Fluent Bit\n(web, schedule, worker)"]
            PLG["PLG Monitoring Task\n(100% FARGATE_SPOT, 0.5 vCPU / 1 GB)"]
            PROM["Prometheus :9090\n(30s scrape, 7d TSDB)"]
            LOKI["Grafana Loki :3100\n(7d / 168h Compactor)"]
            GRAF["Grafana :3000\n(4 Provisioned Dashboards)"]
            YACE["YACE :5000\n(CloudWatch Exporter)"]
        end
        RDS["RDS MariaDB 10.11\n(db.t4g.micro)"]
        REDIS["ElastiCache Redis 7.0\n(cache.t4g.micro)"]
    end

    SNS["AWS SNS\n(frappe-crm-budget-alerts)"]
    CW["AWS CloudWatch\n(7-day Logs & Metrics)"]

    CRM --> FB --> LOKI
    ALB --> CW
    RDS --> CW
    REDIS --> CW
    CW --> YACE --> PROM
    PROM --> GRAF
    LOKI --> GRAF
    PROM -->|Alert Rules| SNS
    ALB -->|:3000| GRAF
```

---

## 2. FinOps Cost Impact Analysis (`ap-south-1`)

| Component | Configuration | Est. Monthly Cost (USD) | FinOps Guardrail |
| :--- | :--- | :---: | :--- |
| **PLG ECS Task** | `0.5 vCPU / 1 GB` on `FARGATE_SPOT` (100%) | ~\$3.80 | Toggleable via `enable_monitoring = false`; 70% Spot discount |
| **Prometheus TSDB** | `30s`–`60s` scrape, `7d` retention | \$0.00 (ephemeral / local) | Prevents unbounded TSDB disk growth |
| **Grafana Loki** | `168h` (7d) compactor retention | \$0.00 (ephemeral / local) | Aligned with Task 15 CloudWatch 7-day policy |
| **CloudWatch Logs** | `/ecs/frappe-crm-monitoring` (`7d`) | ~\$0.50 | Matches Task 15 `var.log_retention_days` |
| **YACE Polling** | `60s` period, `300s` window | ~\$0.70 | Minimizes `GetMetricData` API calls |
| **Total PLG Overhead** | **Within \$50.00/mo Budget** | **~\$5.00/mo** | Leaves comfortable headroom under Task 15 budget |

---

## 3. PromQL & LogQL Cheat Sheet

### PromQL (Prometheus)
- **ALB 5XX Error Rate (%):**
  ```promql
  (sum(rate(aws_applicationelb_httpcode_target_5_xx_count_sum[5m])) / clamp_min(sum(rate(aws_applicationelb_request_count_sum[5m])), 1)) * 100
  ```
- **ECS Fargate CPU Utilization:**
  ```promql
  avg(aws_ecs_cpuutilization_average{dimension_ServiceName="frappe-crm-service"})
  ```
- **ElastiCache Redis Hit Rate (%):**
  ```promql
  (rate(redis_keyspace_hits_total[5m]) / clamp_min(rate(redis_keyspace_hits_total[5m]) + rate(redis_keyspace_misses_total[5m]), 1)) * 100
  ```
- **RDS MariaDB Connection Saturation (%):**
  ```promql
  mysql_global_status_threads_connected / clamp_min(mysql_global_variables_max_connections, 1) * 100
  ```

### LogQL (Grafana Loki)
- **All Frappe CRM Error & Traceback Logs:**
  ```logql
  {project="frappe-crm"} |~ "(?i)(error|exception|traceback|critical)"
  ```
- **Log Ingestion Rate by Service (`web`, `schedule`, `worker`):**
  ```logql
  sum by (service) (rate({project="frappe-crm"}[1m]))
  ```

---

## 4. Local & AWS Verification Runbook

### Local Docker Compose Verification
1. Start the PLG stack:
   ```bash
   docker compose -f monitoring/docker-compose.monitoring.yml up -d
   ```
2. Verify service health:
   - **Prometheus:** `http://localhost:9090/-/healthy` and `http://localhost:9090/targets`
   - **Loki:** `http://localhost:3100/ready`
   - **Grafana:** `http://localhost:3000` (default `admin` / `admin`) — verify 2 datasources (`Prometheus`, `Loki`) and 4 provisioned dashboards under folder **Frappe CRM**.
3. Tear down when finished:
   ```bash
   docker compose -f monitoring/docker-compose.monitoring.yml down
   ```

### Terraform Validation
```bash
cd terraform
terraform fmt -check
terraform validate
terraform plan
```
