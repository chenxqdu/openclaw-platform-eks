name   = "openclaw-eks"
region = "cn-north-1"

phase2_state_path = "../../phase2-eks-infra/terraform/terraform.tfstate"

db_instance_class        = "db.t4g.medium"
db_allocated_storage     = 50
db_max_allocated_storage = 200

enable_s3_backup     = false
platform_namespace   = "openclaw-platform"
