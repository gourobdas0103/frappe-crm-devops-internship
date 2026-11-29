# Task 16: Production Observability Stack (Prometheus, Grafana & Loki)

- **Branch:** `task16-gourobdas0103` (branched from `task15-gourobdas0103`)
- **Region:** `ap-south-1` | **Account:** `394123064953`

## Deliverables

1. **Prometheus (`monitoring/prometheus/`):**
   - `prometheus.yml`: 30s–60s scrape intervals, `7d` TSDB retention, targets for `frappe-crm`, `mysqld-exporter`, `redis-exporter`, and `yace`.
   - `alert-rules.yml`: High HTTP 5XX rate, ECS CPU/Memory > 85%, ALB Target Health down, RDS connection/storage saturation, Fargate Spot interruption warning.
   - `monitoring/yace/config.yml`: CloudWatch metric exporter for ALB, ECS, RDS, and ElastiCache.
2. **Grafana Loki (`monitoring/loki/`):**
   - `loki-config.yml`: `168h` (7-day) compactor retention matching Task 15 CloudWatch governance.
   - `promtail-config.yml`: Local Docker Compose log shipper.
   - `fluent-bit.conf`: AWS FireLens / Fluent Bit config for ECS Fargate (`web`, `schedule`, `worker`).
3. **Grafana Provisioning (`monitoring/grafana/provisioning/`):**
   - `datasources/datasources.yml` & `dashboards/dashboards.yml`
   - 4 JSON dashboards: ECS & ALB Overview, Data Tier Health, Centralized Logs Explorer, FinOps & Spot Efficiency.
4. **Infrastructure & CI/CD:**
   - `monitoring/docker-compose.monitoring.yml` for local PLG stack verification.
   - `terraform/monitoring.tf` with `enable_monitoring` toggle, `FARGATE_SPOT` capacity provider, ALB Port 3000 listener, and 7-day CloudWatch log retention.
   - `.github/workflows/deploy-ecs-bluegreen.yml` updated to validate PLG configs and dashboards.
   - `docs/MONITORING_PLG_ARCHITECTURE.md` enterprise architecture & runbook.
