# OpenClaw Platform EKS - Project Blueprint

## Project Overview

本项目将 OpenClaw SaaS Platform (multi-tenant 管理平台 + Web Console UI) 部署到 AWS EKS.
合并两个来源项目, 分四步完成:

1. **Phase 1 - 准备工作**: 跳板机环境 + Platform 镜像构建推送
2. **Phase 2 - EKS 基础设施**: 100% 原样复制 `sample-OpenClaw-on-AWS-with-Bedrock/eks/`, **不改一行**
3. **Phase 3 - Platform 基础资源**: 独立 Terraform 项目, 部署 RDS/SQS/S3/IAM (读取 Phase 2 的 outputs)
4. **Phase 4 - Platform & UI 部署**: K8s manifests + 部署脚本

---

## Source Projects Reference

### sample-OpenClaw-on-AWS-with-Bedrock (eks/)
- 路径: `/home/ec2-user/sample-OpenClaw-on-AWS-with-Bedrock/eks/`
- **phase2-eks-infra 100% 原样复制**, 不做任何修改:
  - terraform/: main.tf, root.tf, variables.tf, outputs.tf, versions.tf, profiles/, terraform.tfvars.example
  - terraform/modules/: vpc, eks-cluster, storage, bedrock-iam, operator, admin-console, kata, litellm, networking, monitoring, agent-sandbox (共 11 个模块)
  - scripts/: install.sh, build-and-mirror.sh, cleanup.sh, validate.sh, china-image-mirror.sh, integration-test.sh (共 6 个脚本)
  - manifests/examples/: openclaw-bedrock-instance.yaml, openclaw-kata-instance.yaml, openclaw-slack-instance.yaml
  - .gitignore

### openclaw-saas-gcr (cn branch)
- 路径: `/home/ec2-user/openclaw-saas-gcr/` (cn 分支)
- 提供 Platform 源码和部署参考:
  - `platform/` 目录下全部内容 (API, Web Console, Billing, Metrics Exporter)
  - `infra/cdk/stacks/` 中 RDS/SQS/S3/IAM 的资源定义 (翻译为 Terraform)
  - `infra/k8s/`, `infra/k8s-platform/` 中的 K8s manifests
  - `infra/.env.cn` 环境变量模板
  - `infra/scripts/deploy.sh` 部署流程参考

---

## Project Structure

```
openclaw-platform-eks/
├── CLAUDE.md
│
├── phase1-preparation/                     # Phase 1: 准备工作
│   ├── README.md
│   ├── scripts/
│   │   ├── setup-environment.sh            # 跳板机环境准备
│   │   ├── build-and-push.sh               # Platform 镜像构建 & ECR 推送
│   │   └── validate-preparation.sh         # 验证准备完成
│   └── platform/                           # 源码 (从 openclaw-saas-gcr/platform/ 复制)
│       ├── Dockerfile
│       ├── requirements.txt
│       ├── VERSION
│       ├── api/
│       ├── web-console/
│       ├── billing/
│       └── metrics-exporter/
│
├── phase2-eks-infra/                       # Phase 2: EKS 基础设施
│   │
│   │  ========================================================
│   │  100% 原样复制自 sample-OpenClaw-on-AWS-with-Bedrock/eks/
│   │  不改任何一行, 不新增任何文件
│   │  ========================================================
│   │
│   ├── .gitignore
│   ├── terraform/
│   │   ├── main.tf                         # providers, locals (china detection, partition, dns_suffix)
│   │   ├── root.tf                         # module composition (11 modules)
│   │   ├── variables.tf                    # 75+ variables
│   │   ├── outputs.tf                      # configure_kubectl, cluster_name, vpc_id, bedrock_role_arn, etc.
│   │   ├── versions.tf                     # terraform>=1.3.2, aws~>5.95, kubernetes>=2.10, helm~>2.17
│   │   ├── terraform.tfvars.example
│   │   ├── profiles/
│   │   │   └── workshop.tfvars
│   │   └── modules/
│   │       ├── vpc/                        # terraform-aws-modules/vpc/aws, 3 AZ, NAT, VPC Endpoints
│   │       ├── eks-cluster/                # terraform-aws-modules/eks/aws, managed node group, addons
│   │       ├── storage/                    # EBS gp3 + EFS, CSI drivers
│   │       ├── bedrock-iam/                # Bedrock IRSA, "openclaw" namespace
│   │       ├── operator/                   # OpenClaw Operator Helm (v0.22.2)
│   │       ├── admin-console/              # DynamoDB, S3, ECR, Helm, Pod Identity
│   │       ├── kata/                       # Kata Containers + Karpenter bare-metal
│   │       ├── litellm/                    # LiteLLM AI proxy + PostgreSQL
│   │       ├── networking/                 # ALB Controller + CloudFront placeholder
│   │       ├── monitoring/                 # Prometheus + Grafana (kube-prometheus-stack)
│   │       └── agent-sandbox/              # Agent Sandbox namespace
│   ├── scripts/
│   │   ├── install.sh                      # 交互式部署向导 + workshop shortcut
│   │   ├── build-and-mirror.sh             # Admin console build + upstream image mirror to ECR
│   │   ├── cleanup.sh                      # terraform destroy wrapper
│   │   ├── validate.sh                     # post-deploy validation
│   │   ├── china-image-mirror.sh           # China ECR image mirror
│   │   └── integration-test.sh             # End-to-end admin console tests
│   └── manifests/
│       └── examples/
│           ├── openclaw-bedrock-instance.yaml
│           ├── openclaw-kata-instance.yaml
│           └── openclaw-slack-instance.yaml
│
├── phase3-platform-infra/                  # Phase 3: Platform 基础资源 (独立 Terraform)
│   ├── README.md
│   ├── terraform/
│   │   ├── main.tf                         # providers + data sources (读取 phase2 state)
│   │   ├── variables.tf                    # 输入变量
│   │   ├── outputs.tf                      # 供 phase4 使用的 outputs
│   │   ├── versions.tf                     # provider versions (与 phase2 保持一致)
│   │   ├── terraform.tfvars.example
│   │   └── modules/
│   │       ├── rds/                        # RDS PostgreSQL
│   │       ├── sqs/                        # SQS 消息队列
│   │       ├── s3/                         # S3 备份桶
│   │       └── platform-iam/               # Platform Pod Identity
│   └── scripts/
│       ├── deploy.sh                       # 一键部署
│       └── validate.sh                     # 验证 RDS/SQS/IAM
│
├── phase4-platform-deploy/                 # Phase 4: Platform & UI K8s 部署
│   ├── README.md
│   ├── manifests/
│   │   ├── namespace.yaml
│   │   ├── platform-api/
│   │   │   ├── deployment.yaml
│   │   │   ├── service.yaml
│   │   │   ├── ingress.yaml
│   │   │   └── rbac.yaml
│   │   ├── billing-consumer/
│   │   │   └── deployment.yaml
│   │   ├── platform-resources/
│   │   │   ├── storageclass.yaml
│   │   │   └── karpenter-nodepool.yaml
│   │   └── examples/
│   │       ├── openclaw-bedrock-instance.yaml
│   │       └── openclaw-china-instance.yaml
│   ├── config/
│   │   ├── .env.example
│   │   └── platform-secret.yaml.tpl
│   └── scripts/
│       ├── deploy-platform.sh
│       ├── update-platform.sh
│       └── validate-platform.sh
│
└── docs/
    └── architecture.md
```

---

## Phase 1: 准备工作 (Preparation)

**目标**: 准备执行环境, 构建并推送 Platform 专属镜像

### 部署步骤

```bash
cd phase1-preparation/

# 1. 环境准备 (在跳板机/EC2 上执行)
./scripts/setup-environment.sh

# 2. 配置 AWS credentials
aws configure  # 或设置环境变量

# 3. 构建 Platform 镜像 & 推送 ECR
./scripts/build-and-push.sh --region cn-northwest-1 --name openclaw-prod --profile zhy

# 4. Mirror 上游镜像 (使用 phase2 脚本, China region 必须)
cd ../phase2-eks-infra/
./scripts/build-and-mirror.sh --region cn-northwest-1 --name openclaw-prod --profile zhy --mirror
# 或: ./scripts/china-image-mirror.sh

# 5. 验证
cd ../phase1-preparation/
./scripts/validate-preparation.sh
```

### scripts/setup-environment.sh

安装以下工具 (参考: openclaw-saas-gcr/EC2.md + eks/scripts/install.sh prerequisites):

| 工具 | 版本要求 | 用途 |
|------|---------|------|
| terraform | >= 1.3.2 | 基础设施部署 |
| aws-cli | v2 | AWS 资源管理 |
| kubectl | latest | K8s 管理 |
| helm | >= 3.x | K8s package manager |
| docker + buildx | latest | 镜像构建 (linux/arm64) |
| node | >= 22 | Vite 7 web console 构建 |
| python | >= 3.11 | 本地测试 |
| jq | latest | JSON 处理 |

### scripts/build-and-push.sh

Platform 专属镜像构建 (参考: openclaw-saas-gcr/README.md 的 docker buildx build 命令):

| 镜像名 | Dockerfile | 说明 |
|--------|-----------|------|
| openclaw-saas-platform:v{VERSION} | platform/Dockerfile | multi-stage: Node 22 build React → Python 3.11 runtime |
| openclaw-saas-metrics-exporter:v{VERSION} | platform/metrics-exporter/Dockerfile | Python 3.11 + boto3 |
| openclaw-saas-billing-consumer:v{VERSION} | platform/billing/Dockerfile | Python 3.11 + asyncpg |

功能:
1. ECR login (支持 aws-cn partition, .com.cn endpoint)
2. 创建/确保 ECR repos 存在 (idempotent)
3. `docker buildx build --platform linux/arm64 --push` 逐个构建推送
4. 参数: `--region`, `--name` (stack name), `--profile` (aws profile), `--skip-build`

注意: 上游镜像 mirror (openclaw, operator, nginx, otel 等) 由 phase2 自带的 build-and-mirror.sh / china-image-mirror.sh 负责.

### platform/ 源码

从 openclaw-saas-gcr/platform/ **原样复制**, 包括:
- `Dockerfile`, `requirements.txt`, `VERSION` (0.9.58)
- `api/` - FastAPI backend (main.py, config.py, database.py, models/, routers/, services/, templates/)
- `web-console/` - React 19 + Vite 7 (package.json, vite.config.js, src/)
- `billing/` - SQS consumer (Dockerfile, VERSION 0.1.1, *.py)
- `metrics-exporter/` - Agent pod sidecar (Dockerfile, VERSION 0.3.1, *.py)

---

## Phase 2: EKS 基础设施 (100% 复制自 eks/)

**目标**: 部署 VPC, EKS Cluster, Storage, Operator 等核心基础设施

### 核心原则

```
phase2-eks-infra/ = sample-OpenClaw-on-AWS-with-Bedrock/eks/ 的精确副本
不改任何一行代码, 不新增任何文件, 不删除任何文件
```

这样做的好处:
- 上游 eks/ 项目有更新时, 可以直接覆盖同步
- 不引入维护负担, 不产生分叉
- EKS 基础设施与 Platform 资源各自独立 Terraform state, 互不干扰

### 部署步骤

```bash
cd phase2-eks-infra/

# 交互式部署
./scripts/install.sh

# 或 workshop 快速部署
./scripts/install.sh workshop

# 或手动
cd terraform/
cp terraform.tfvars.example terraform.tfvars
# 编辑 terraform.tfvars
terraform init && terraform apply

# 配置 kubectl
$(terraform -chdir=terraform output -raw configure_kubectl)

# 验证
./scripts/validate.sh
```

### 完整内容清单 (原样复制, 仅作说明)

#### Terraform Root Files
| 文件 | 说明 |
|------|------|
| main.tf | providers (AWS, Kubernetes, Helm, kubectl), locals (is_china_region, partition, dns_suffix, ami_type, default_tags) |
| root.tf | 11 个 module 调用: 核心 (vpc, eks_cluster, storage, bedrock_iam, operator) + 可选 (admin_console, kata, networking, monitoring, litellm, agent_sandbox) |
| variables.tf | 75+ variables: name, region, eks_cluster_version, vpc_cidr, architecture, core_instance_types, core_node_count, enable_kata/karpenter/alb/efs/litellm/monitoring/admin_console/agent_sandbox 等 |
| outputs.tf | configure_kubectl, cluster_name, cluster_endpoint, operator_namespace, openclaw_namespace, vpc_id, bedrock_role_arn, admin_console_url, admin_console_ecr |
| versions.tf | terraform >= 1.3.2, aws ~> 5.95, kubernetes >= 2.10, helm ~> 2.17, kubectl >= 2.0 |

#### Terraform Modules (11 个)
| Module | 文件 | 说明 |
|--------|------|------|
| vpc/ | main.tf, variables.tf, outputs.tf | terraform-aws-modules/vpc/aws (~5.0), 3 AZ, single NAT GW, Karpenter/ALB tags |
| eks-cluster/ | main.tf, variables.tf, outputs.tf | terraform-aws-modules/eks/aws (~20.24), K8s 1.35, managed node group (m6g.xlarge), EBS/EFS CSI + Pod Identity addons, KMS |
| storage/ | main.tf, variables.tf, outputs.tf | EBS gp3 StorageClass (always) + EFS (conditional, encrypted, IA 30d lifecycle) |
| bedrock-iam/ | main.tf, variables.tf, outputs.tf | "openclaw" ns, Bedrock IRSA role, ServiceAccount "openclaw-sandbox" |
| operator/ | main.tf, variables.tf, outputs.tf | Helm: openclaw-operator (v0.22.2), CRDs install+keep, China mirror |
| admin-console/ | main.tf, variables.tf, outputs.tf | DynamoDB single-table, S3, ECR, IAM Pod Identity, Helm, bootstrap admin, demo data |
| kata/ | main.tf, variables.tf, outputs.tf, versions.tf | Kata deploy Helm (v3.27.0), RuntimeClass, Karpenter EC2NodeClass+NodePool, devmapper |
| litellm/ | main.tf, variables.tf, outputs.tf, versions.tf | LiteLLM Helm, Pod Identity Bedrock, PostgreSQL sub-chart, Claude Sonnet default |
| networking/ | main.tf, variables.tf, outputs.tf | ALB Controller IRSA + Helm, CloudFront placeholder |
| monitoring/ | main.tf, variables.tf, outputs.tf | kube-prometheus-stack (v65.1.0), Grafana standalone, public.ecr.aws mirrors |
| agent-sandbox/ | main.tf, variables.tf, outputs.tf | "agent-sandbox-system" namespace |

#### Scripts (6 个)
| 脚本 | 说明 |
|------|------|
| install.sh | 交互式部署向导: region, cluster name, architecture, kata, admin console → 生成 tfvars → terraform apply; workshop shortcut |
| build-and-mirror.sh | 构建 admin console image + mirror 14 个上游镜像到 ECR; --region, --name, --profile, --mirror flags |
| cleanup.sh | delete OpenClawInstances → terraform destroy |
| validate.sh | 检查: nodes, coredns, StorageClasses, operator, CRD, namespace, ServiceAccount |
| china-image-mirror.sh | China ECR mirror (busybox, nginx, uv, openclaw, otel); --platform linux/arm64 |
| integration-test.sh | Admin console E2E: login, operator status, deploy agent, PVC check, registry override |

#### Manifests (3 个)
| 文件 | 说明 |
|------|------|
| openclaw-bedrock-instance.yaml | Bedrock instance: IRSA, EFS 10Gi, Gateway, 500m-2CPU/1Gi-4Gi |
| openclaw-kata-instance.yaml | Kata VM isolation: kata-qemu RuntimeClass, bare-metal nodeSelector |
| openclaw-slack-instance.yaml | Slack bot: envFrom slack-credentials secret |

### Phase 2 的关键 Outputs (Phase 3 需要引用)

```
configure_kubectl  → aws eks update-kubeconfig 命令
cluster_name       → EKS cluster 名称
cluster_endpoint   → EKS API server endpoint
vpc_id             → VPC ID
bedrock_role_arn   → Bedrock access IAM role ARN
openclaw_namespace → "openclaw"
```

Phase 3 需要的但 phase2 outputs 中不直接暴露的, 可通过 `terraform_remote_state` 或 `data` sources 获取:
- `module.vpc.private_subnets` → RDS subnet group
- `module.vpc.vpc_cidr_block` → RDS security group ingress
- `module.eks_cluster.cluster_name` → Pod Identity association
- `module.eks_cluster.node_security_group_id` → 如需 SG 引用

---

## Phase 3: Platform 基础资源 (独立 Terraform)

**目标**: 部署 Platform 所需的 AWS 托管服务 (RDS, SQS, S3) 和 IAM 角色

### 核心设计

- **独立 Terraform state**: 与 Phase 2 分开, 各自管理生命周期
- **读取 Phase 2 outputs**: 通过 `terraform_remote_state` data source 或直接传入 variables
- **IaC 风格**: 与 eks/ 保持一致 (同版本 providers, 同模块化结构)
- **资源定义**: 从 openclaw-saas-gcr/infra/cdk/stacks/ 翻译为 Terraform

### 部署步骤

```bash
cd phase3-platform-infra/

# 配置
cd terraform/
cp terraform.tfvars.example terraform.tfvars
# 编辑 terraform.tfvars: 设置 phase2_state_path 或直接填写 vpc_id 等

terraform init && terraform apply

# 验证
cd ..
./scripts/validate.sh
```

### terraform/main.tf

```hcl
# --- Providers ---
# 与 phase2 保持一致的 provider 配置

provider "aws" {
  region = local.region
}

# --- Read Phase 2 State ---
data "terraform_remote_state" "eks" {
  backend = "local"  # 或 "s3" 如果 phase2 用了 remote backend
  config = {
    path = var.phase2_state_path  # e.g. "../../phase2-eks-infra/terraform/terraform.tfstate"
  }
}

# --- Locals ---
locals {
  region          = var.region
  name            = var.name
  is_china_region = startswith(local.region, "cn-")
  partition       = local.is_china_region ? "aws-cn" : "aws"
  dns_suffix      = local.is_china_region ? "amazonaws.com.cn" : "amazonaws.com"

  # 从 phase2 state 读取
  vpc_id             = data.terraform_remote_state.eks.outputs.vpc_id
  cluster_name       = data.terraform_remote_state.eks.outputs.cluster_name

  tags = {
    Project   = local.name
    Component = "platform-infra"
    ManagedBy = "terraform"
  }
}

# --- VPC Data (从 phase2 的 VPC 获取 subnets) ---
data "aws_vpc" "eks" {
  id = local.vpc_id
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [local.vpc_id]
  }
  tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }
}

# --- Modules ---

module "rds" {
  source = "./modules/rds"

  name               = local.name
  vpc_id             = local.vpc_id
  vpc_cidr           = data.aws_vpc.eks.cidr_block
  private_subnet_ids = data.aws_subnets.private.ids
  instance_class     = var.db_instance_class
  allocated_storage  = var.db_allocated_storage
  max_allocated_storage = var.db_max_allocated_storage
  engine_version     = var.db_engine_version
  tags               = local.tags
}

module "sqs" {
  source = "./modules/sqs"

  name = local.name
  tags = local.tags
}

module "s3_backup" {
  source = "./modules/s3"
  count  = var.enable_s3_backup ? 1 : 0

  name = local.name
  tags = local.tags
}

module "platform_iam" {
  source = "./modules/platform-iam"

  name               = local.name
  cluster_name       = local.cluster_name
  platform_namespace = var.platform_namespace
  partition          = local.partition
  dns_suffix         = local.dns_suffix
  sqs_queue_arn      = module.sqs.queue_arn
  rds_secret_arn     = module.rds.secret_arn
  tags               = local.tags
}
```

### terraform/variables.tf

```hcl
variable "name" {
  description = "Project/stack name (should match phase2)"
  type        = string
  default     = "openclaw-eks"
}

variable "region" {
  description = "AWS region (should match phase2)"
  type        = string
  default     = "cn-northwest-1"
}

variable "phase2_state_path" {
  description = "Path to phase2 terraform state file"
  type        = string
  default     = "../../phase2-eks-infra/terraform/terraform.tfstate"
}

# --- RDS ---
variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t4g.medium"
}

variable "db_allocated_storage" {
  description = "Initial allocated storage (GB)"
  type        = number
  default     = 50
}

variable "db_max_allocated_storage" {
  description = "Maximum auto-scaling storage (GB)"
  type        = number
  default     = 200
}

variable "db_engine_version" {
  description = "PostgreSQL engine version"
  type        = string
  default     = "16"
}

# --- S3 ---
variable "enable_s3_backup" {
  description = "Enable S3 backup bucket"
  type        = bool
  default     = false
}

# --- Platform ---
variable "platform_namespace" {
  description = "K8s namespace for Platform API"
  type        = string
  default     = "openclaw-platform"
}
```

### terraform/outputs.tf

```hcl
output "rds_endpoint" {
  description = "RDS PostgreSQL endpoint (host:port)"
  value       = module.rds.endpoint
}

output "rds_port" {
  description = "RDS PostgreSQL port"
  value       = module.rds.port
}

output "rds_secret_arn" {
  description = "Secrets Manager ARN for RDS password"
  value       = module.rds.secret_arn
}

output "rds_db_name" {
  description = "RDS database name"
  value       = module.rds.db_name
}

output "sqs_queue_url" {
  description = "SQS usage events queue URL"
  value       = module.sqs.queue_url
}

output "sqs_dlq_url" {
  description = "SQS dead letter queue URL"
  value       = module.sqs.dlq_url
}

output "platform_role_arn" {
  description = "IAM role ARN for Platform API Pod Identity"
  value       = module.platform_iam.role_arn
}

output "s3_backup_bucket" {
  description = "S3 backup bucket name"
  value       = var.enable_s3_backup ? module.s3_backup[0].bucket_name : ""
}

output "ecr_registry" {
  description = "ECR registry URL"
  value       = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${local.region}.${local.dns_suffix}"
}
```

### terraform/versions.tf

与 phase2 保持一致:
```hcl
terraform {
  required_version = ">= 1.3.2"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.95" }
  }
}
```

### Terraform Modules (4 个)

#### modules/rds/

资源定义参考: `openclaw-saas-gcr/infra/cdk/stacks/rds.py`, 用 Terraform 实现.

**main.tf**:
- `random_password` - 16 字符, 排除特殊字符
- `aws_secretsmanager_secret` + `aws_secretsmanager_secret_version` - 存储 DB 密码
- `aws_db_subnet_group` - 使用 private subnets
- `aws_security_group` - ingress 5432 from VPC CIDR only, egress all
- `aws_db_instance`:
  - engine: `postgres`, engine_version: `16`
  - instance_class: `db.t4g.medium` (Graviton)
  - storage_type: `gp3`, storage_encrypted: true
  - allocated_storage: 50, max_allocated_storage: 200 (autoscaling)
  - backup_retention_period: 7, delete_automated_backups: false
  - final_snapshot_identifier: `{name}-final-snapshot`
  - maintenance_window: `"Sun:04:00-Sun:05:00"`
  - publicly_accessible: false
  - db_name: `"openclaw"`
  - username: `"openclaw"`
  - password: from random_password (stored in Secrets Manager)

**variables.tf**: name, vpc_id, vpc_cidr, private_subnet_ids, instance_class, allocated_storage, max_allocated_storage, engine_version, tags

**outputs.tf**: endpoint, port, secret_arn, security_group_id, db_name, username

#### modules/sqs/

资源定义参考: `openclaw-saas-gcr/infra/cdk/stacks/sqs.py`

**main.tf**:
- `aws_sqs_queue "usage_events_dlq"`:
  - message_retention_seconds: 1209600 (14 days)
- `aws_sqs_queue "usage_events"`:
  - visibility_timeout_seconds: 300
  - message_retention_seconds: 345600 (4 days)
  - redrive_policy: DLQ ARN, maxReceiveCount: 3

**variables.tf**: name, tags

**outputs.tf**: queue_url, queue_arn, dlq_url, dlq_arn

#### modules/s3/

资源定义参考: `openclaw-saas-gcr/infra/cdk/stacks/s3.py`

**main.tf**:
- `aws_s3_bucket`
- `aws_s3_bucket_versioning` - enabled
- `aws_s3_bucket_lifecycle_configuration` - transition → GLACIER after 30 days
- `aws_s3_bucket_server_side_encryption_configuration` - AES256
- `aws_s3_bucket_public_access_block` - all blocked

**variables.tf**: name, tags

**outputs.tf**: bucket_name, bucket_arn

#### modules/platform-iam/

资源定义参考: `openclaw-saas-gcr/infra/cdk/stacks/iam.py`, 用 Pod Identity 实现 (与 eks/ admin-console module 一致).

**main.tf**:
- `aws_iam_role "platform_api"`:
  - trust policy: `pods.eks.${var.dns_suffix}` (支持 China .com.cn)
  - 参考 eks/ modules/admin-console/main.tf 中的 Pod Identity trust policy 写法
- `aws_iam_role_policy "platform_api"`:
  - SQS: SendMessage, ReceiveMessage, DeleteMessage, GetQueueAttributes (on sqs_queue_arn)
  - Secrets Manager: GetSecretValue (on rds_secret_arn)
  - ECR: GetAuthorizationToken, BatchGetImage, GetDownloadUrlForLayer
  - CloudWatch Logs: CreateLogGroup, CreateLogStream, PutLogEvents
- `aws_eks_pod_identity_association`:
  - cluster_name, namespace: var.platform_namespace
  - service_account: "platform-api"
  - role_arn: aws_iam_role.platform_api.arn

**variables.tf**: name, cluster_name, platform_namespace, partition, dns_suffix, sqs_queue_arn, rds_secret_arn, tags

**outputs.tf**: role_arn, role_name

### scripts/deploy.sh

简单的 terraform wrapper:
```bash
cd terraform/
terraform init -input=false
terraform apply
```

### scripts/validate.sh

```bash
# 检查 RDS endpoint 可连通
RDS_ENDPOINT=$(terraform -chdir=terraform output -raw rds_endpoint)
nc -z -w5 $(echo $RDS_ENDPOINT | cut -d: -f1) 5432

# 检查 SQS queue 存在
SQS_URL=$(terraform -chdir=terraform output -raw sqs_queue_url)
aws sqs get-queue-attributes --queue-url "$SQS_URL" --attribute-names ApproximateNumberOfMessages

# 检查 Platform IAM role 存在
ROLE_ARN=$(terraform -chdir=terraform output -raw platform_role_arn)
aws iam get-role --role-name $(echo $ROLE_ARN | awk -F/ '{print $NF}')

# 检查 Pod Identity association
CLUSTER=$(terraform -chdir=../phase2-eks-infra/terraform output -raw cluster_name)
aws eks list-pod-identity-associations --cluster-name "$CLUSTER"
```

---

## Phase 4: Platform & UI 部署 (K8s Application)

**目标**: 在 EKS 上部署 Platform API (含 Web Console), Billing Consumer

### 部署步骤

```bash
cd phase4-platform-deploy/

# 1. 配置环境变量
cp config/.env.example config/.env
# 编辑 .env: 设置 ADMIN_EMAIL, ADMIN_PASSWORD, JWT_SECRET, AVAILABLE_CHANNELS

# 2. 一键部署
./scripts/deploy-platform.sh

# 3. 验证
./scripts/validate-platform.sh

# 4. (可选) 部署 OpenClaw 实例
kubectl apply -f manifests/examples/openclaw-bedrock-instance.yaml
```

### scripts/deploy-platform.sh 执行流程

参考: `openclaw-saas-gcr/infra/scripts/deploy.sh` 的 K8s 部署部分

```
1. 从 phase2 terraform output 获取: cluster_name, bedrock_role_arn
2. 从 phase3 terraform output 获取: rds_endpoint, rds_secret_arn, sqs_queue_url, ecr_registry, platform_role_arn
3. 从 config/.env 加载: ADMIN_EMAIL, ADMIN_PASSWORD, JWT_SECRET, AVAILABLE_CHANNELS, 镜像版本
4. 从 Secrets Manager 读取 RDS 密码, 拼接 DATABASE_URL
5. kubectl create namespace openclaw-platform
6. 渲染 & apply K8s Secret (platform-secret.yaml.tpl → envsubst)
7. Apply RBAC: ServiceAccount "platform-api" (无需手动加 Pod Identity annotation, phase3 已通过 aws_eks_pod_identity_association 绑定)
8. Apply Deployment: platform-api (image from ECR, replicas=1)
9. Apply Service + Ingress (if ALB Controller enabled in phase2)
10. Apply billing-consumer Deployment
11. kubectl rollout status + curl health check
12. 输出: Platform URL, Web Console URL (/console/)
```

参数: `--skip-secret` (Secret 已存在), `--skip-ingress` (无 ALB Controller)

### manifests/ 说明

| 文件 | 参考来源 | 说明 |
|------|---------|------|
| namespace.yaml | openclaw-saas-gcr/infra/k8s/platform/namespace.yaml | openclaw-platform namespace |
| platform-api/deployment.yaml | openclaw-saas-gcr/infra/k8s/platform/deployment.yaml | Deployment: uvicorn port 8000, health /health, env from Secret |
| platform-api/service.yaml | openclaw-saas-gcr/infra/k8s/platform/service.yaml | Service: ClusterIP or LoadBalancer |
| platform-api/ingress.yaml | openclaw-saas-gcr/infra/k8s/platform/ingress.yaml | ALB Ingress: path-based routing, SSL |
| platform-api/rbac.yaml | openclaw-saas-gcr/infra/k8s/platform/rbac.yaml | ServiceAccount, Role, RoleBinding |
| billing-consumer/deployment.yaml | openclaw-saas-gcr/infra/k8s-platform/billing-consumer.yaml | SQS consumer → PostgreSQL |
| platform-resources/storageclass.yaml | openclaw-saas-gcr/infra/k8s-platform/ | gp3 StorageClass (备用) |
| platform-resources/karpenter-nodepool.yaml | openclaw-saas-gcr/infra/k8s-platform/ | Karpenter NodePool (备用) |

### config/.env.example

参考: `openclaw-saas-gcr/infra/.env.cn`

```bash
# === 用户必填 ===
ADMIN_EMAIL=admin@example.com
ADMIN_PASSWORD=changeme
JWT_SECRET=                              # openssl rand -hex 32

# === 按需修改 ===
AVAILABLE_CHANNELS=feishu,wecom          # China: feishu,wecom; Global: 留空
DEFAULT_AGENT_IMAGE=openclaw/openclaw
DEFAULT_AGENT_IMAGE_TAG=latest
METRICS_EXPORTER_REPO=openclaw-saas-metrics-exporter
METRICS_EXPORTER_TAG=v0.3.1
BILLING_CONSUMER_REPO=openclaw-saas-billing-consumer
BILLING_CONSUMER_TAG=v0.1.1
PLATFORM_VERSION=v0.9.58
LOG_LEVEL=INFO

# === 以下由 deploy-platform.sh 自动从 terraform output 获取, 无需手动填写 ===
# AWS_REGION=
# AWS_PARTITION=
# AWS_ACCOUNT_ID=
# ECR_REGISTRY=
# DATABASE_URL=
# SQS_QUEUE_URL=
# K8S_IN_CLUSTER=true
```

### Platform API K8s Secret 内容

deploy-platform.sh 合并 terraform outputs + .env 后生成:

```
DATABASE_URL=postgresql+asyncpg://openclaw:{password}@{rds_endpoint}/openclaw
SQS_QUEUE_URL=https://sqs.{region}.{dns_suffix}/{account}/{name}-usage-events
JWT_SECRET={from .env}
AWS_REGION={from terraform}
AWS_PARTITION={aws or aws-cn}
AWS_ACCOUNT_ID={from terraform}
ECR_REGISTRY={account}.dkr.ecr.{region}.{dns_suffix}
ADMIN_EMAIL={from .env}
ADMIN_PASSWORD={from .env}
AVAILABLE_CHANNELS={from .env}
DEFAULT_AGENT_IMAGE={from .env}
DEFAULT_AGENT_IMAGE_TAG={from .env}
METRICS_EXPORTER_REPO={from .env}
METRICS_EXPORTER_TAG={from .env}
BILLING_CONSUMER_REPO={from .env}
BILLING_CONSUMER_TAG={from .env}
K8S_IN_CLUSTER=true
LOG_LEVEL={from .env}
```

---

## Key Architecture Decisions

### 1. Phase 2 与 Phase 3 分离, eks/ 零修改
- phase2-eks-infra = eks/ 精确副本, 上游更新可直接覆盖同步
- phase3-platform-infra = 独立 Terraform state, 通过 `terraform_remote_state` 读取 phase2 的 VPC/EKS 信息
- 各自独立部署/销毁, 互不影响

### 2. IaC: 统一 Terraform
- Phase 2: 保留 eks/ 原有 Terraform
- Phase 3: 新建 Terraform, 与 phase2 使用相同 provider versions
- openclaw-saas-gcr 的 CDK stacks (RDS, SQS, S3, IAM) 翻译为 Terraform modules

### 3. Phase 3 读取 Phase 2 的方式
- 首选: `terraform_remote_state` data source 指向 phase2 的 state 文件
- 备选: 手动将 phase2 outputs 填入 phase3 的 terraform.tfvars
- 补充: `data.aws_vpc`, `data.aws_subnets` 根据 vpc_id + tags 查询 private subnets

### 4. Pod Identity for Platform
- 与 eks/ 项目 admin-console module 保持一致的模式
- phase3 中 `aws_eks_pod_identity_association` 绑定 cluster + namespace + service_account
- phase4 K8s manifests 中 ServiceAccount 无需手动加 annotation

### 5. Image Push 分工
- Phase 1 build-and-push.sh: 构建 Platform 专属镜像 (platform, metrics-exporter, billing-consumer)
- Phase 2 build-and-mirror.sh / china-image-mirror.sh: mirror 上游镜像 (openclaw, operator, nginx, otel 等)
- 两者互不干扰, 各司其职

### 6. China Region 自动适配
- Phase 2: eks/ 自带 china detection (is_china_region, partition, dns_suffix)
- Phase 3: 同样的 locals 逻辑, 独立计算
- Phase 1/4: 脚本中通过 region prefix "cn-" 判断

---

## Version References

| Component | Version | Source |
|-----------|---------|-------|
| Platform API | 0.9.58 | openclaw-saas-gcr/platform/VERSION |
| Metrics Exporter | 0.3.1 | openclaw-saas-gcr/platform/metrics-exporter/VERSION |
| Billing Consumer | 0.1.1 | openclaw-saas-gcr/platform/billing/VERSION |
| OpenClaw Operator | 0.22.2 | eks/ modules/operator |
| Kata Deploy | 3.27.0 | eks/ modules/kata |
| kube-prometheus-stack | 65.1.0 | eks/ modules/monitoring |
| EKS | 1.35 | eks/ variables.tf |
| PostgreSQL (RDS) | 16 | phase3 modules/rds |
| Terraform | >= 1.3.2 | eks/ versions.tf |
| AWS Provider | ~> 5.95 | eks/ versions.tf |
| Node.js | 22+ | Vite 7 web console build |
| Python | 3.11 | Platform API runtime |

---

## Implementation Order

1. **Copy eks/ → phase2-eks-infra/**: `cp -r sample-OpenClaw-on-AWS-with-Bedrock/eks/* phase2-eks-infra/`
2. **Copy platform/ → phase1-preparation/platform/**: `cp -r openclaw-saas-gcr/platform/* phase1-preparation/platform/`
3. **Write phase1 scripts**: setup-environment.sh, build-and-push.sh, validate-preparation.sh
4. **Write phase3 Terraform**: main.tf, variables.tf, outputs.tf, versions.tf + 4 modules (rds, sqs, s3, platform-iam)
5. **Write phase3 scripts**: deploy.sh, validate.sh
6. **Write phase4 K8s manifests**: namespace, platform-api/, billing-consumer/, platform-resources/, examples/
7. **Write phase4 scripts**: deploy-platform.sh, update-platform.sh, validate-platform.sh
8. **Write phase4 config**: .env.example, platform-secret.yaml.tpl
9. **Write README.md** for each phase

---

## Deployment Sequence Summary

```
Phase 1                Phase 2                Phase 3              Phase 4
准备工作                EKS 基础设施            Platform AWS 资源      Platform K8s 部署
─────────────────────────────────────────────────────────────────────────────────
setup-environment.sh
build-and-push.sh  ──→ install.sh          ──→ terraform apply  ──→ deploy-platform.sh
                       build-and-mirror.sh      validate.sh          validate-platform.sh
                       validate.sh

输出:                   输出:                   输出:                 输出:
  ECR 中的 Platform      VPC, EKS Cluster        RDS endpoint          Platform URL
  镜像                    StorageClasses          SQS queue URL         Web Console /console/
                          Operator                Platform IAM role     Billing Consumer
                          Bedrock IAM role        (Secrets Manager)
```
