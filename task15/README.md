# Task 15: Frappe CRM Enterprise Cloud Architecture & FinOps Optimization

**Project:** `PearlThoughts-Intern-DevOps/frappe-crm-devops-internship`  
**Candidate:** Gourob Das (`gourobdas0103`)  
**AWS Account ID:** `394123064953`  
**Target Region:** `ap-south-1` (Asia Pacific - Mumbai)  
**Branch:** `task15-gourobdas0103`  
**Framework:** FinOps Foundation Operating Model (*Inform, Optimize, Operate*)  

---

## 1. Project Overview

This project deploys **Frappe CRM** as a production-grade, zero-downtime, cost-optimized containerized application on **AWS ECS Fargate** using **Terraform (IaC)** and **GitHub Actions CI/CD**.

- **Compute Layer:** Serverless **AWS ECS Fargate** (`frappe-crm-cluster` / `frappe-crm-service`) running a hybrid **Fargate On-Demand + Fargate Spot** strategy (1 guaranteed base Fargate task + 80% Spot allocation for scale-out tasks).
- **Load Balancing & Blue-Green Routing:** **Application Load Balancer (ALB)** with Blue (`Port 80`) and Green (`Port 8080`) target groups, tuned `30s` idle timeout, and CodeDeploy deployment controller.
- **Data & Caching Tier:** **Amazon RDS MariaDB 10.11** (`db.t4g.micro`, `20 GB gp3` with `50 GB` storage autoscaling cap) and **Amazon ElastiCache Redis 7.0** (`cache.t4g.micro`) inside private subnets.
- **Private Networking (FinOps):** **AWS S3 Gateway Endpoint** (`$0.00/GB` container layer pulls) and **PrivateLink Interface Endpoints** for ECR API, ECR DKR, CloudWatch Logs, and Secrets Manager.
- **Governance & Observability:** Standardized AWS Cost Allocation Tags (`CostCenter = DevOps-FinOps`), `$50.00 USD/month` **AWS Budget** with 80% actual / 100% forecasted SNS + email alerts, 7-day CloudWatch log retention, and 5-release ECR lifecycle policies.

---

## 2. Live Production Endpoints

- **Frappe CRM Workspace (Vue 3 SPA):** [http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/crm](http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/crm)
- **CRM Leads List View:** [http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/crm/leads/view/list](http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/crm/leads/view/list)
- **Frappe Backend Desk:** [http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/app](http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/app)
- **Health Check API:** [http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/api/method/frappe.ping](http://frappe-crm-alb-1813979553.ap-south-1.elb.amazonaws.com/api/method/frappe.ping)

---

## 3. FinOps Cost Savings Summary (`ap-south-1`)

| Optimization Area | Task 14 Baseline | Task 15 Optimized | Monthly Savings |
| :--- | :--- | :--- | :--- |
| **ECS Compute** | 2 On-Demand tasks 24/7 ($72.08) | 1 Base Fargate + Spot scheduled ($42.79) | **+$29.29 / mo (40.6%)** |
| **NAT Data Transfer** | ~100 GB over NAT GW ($4.50) | Free S3 Gateway Endpoint ($0.00) | **+$4.50 / mo (100%)** |
| **ECR Registry Storage** | Unmanaged ~36 GB ($3.60) | Last 5 tagged + 1-day untagged ($0.60) | **+$3.00 / mo (83.3%)** |
| **CloudWatch Logs** | Indefinite retention ($5.00+) | 7-day retention policy ($0.13) | **+$4.87 / mo (97.4%)** |
| **Total Monthly Run Rate** | **$174.53 / month** | **$136.87 / month** | **+$37.66 / mo (21.6% Immediate)** |

*(Under peak 4-task load, total savings scale to **+$90.21 / month / 36.6% reduction**.)*

---

## 4. Repository Structure (Task 15 Deliverables)

```text
task15/
├── README.md                           # Project overview & Task 15 index
├── docs/
│   ├── FINOPS_COST_OPTIMIZATION.md     # Full FinOps architecture, Mermaid diagrams & runbook
│   └── COST_BREAKDOWN.md               # Itemized ap-south-1 pricing & ROI model
└── terraform/
    ├── autoscaling.tf                  # Fargate Spot capacity providers, target tracking & schedules
    ├── finops.tf                       # ECR lifecycle policies, VPC Endpoints & cost tagging
    └── budgets.tf                      # AWS $50/mo Budget, SNS topic & email alerts
```

---

## 5. Quick Verification Commands

```bash
# Validate Terraform configuration
cd terraform && terraform fmt -check && terraform validate

# Verify live VPC Endpoints
aws ec2 describe-vpc-endpoints --region ap-south-1

# Verify ECS Capacity Providers & Auto-Scaling
aws ecs describe-clusters --clusters frappe-crm-cluster --region ap-south-1
aws application-autoscaling describe-scalable-targets --service-namespace ecs --region ap-south-1

# Verify AWS Budget
aws budgets describe-budget --account-id 394123064953 --budget-name frappe-crm-monthly-cost-budget --region ap-south-1
```

---

## 6. Links & Pull Request

- **GitHub Fork Branch:** [https://github.com/gourobdas0103/frappe-crm-devops-internship/tree/task15-gourobdas0103](https://github.com/gourobdas0103/frappe-crm-devops-internship/tree/task15-gourobdas0103)
- **Create Upstream PR:** [Open Task 15 PR against main](https://github.com/PearlThoughts-Intern-DevOps/frappe-crm-devops-internship/compare/main...gourobdas0103:frappe-crm-devops-internship:task15-gourobdas0103?expand=1)
