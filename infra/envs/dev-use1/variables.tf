variable "region" {
  type    = string
  default = "us-east-1"

  validation {
    condition     = var.region == "us-east-1"
    error_message = "FinSig Virginia dev is pinned to us-east-1."
  }
}

variable "name" {
  type    = string
  default = "finsig-dev-use1"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,30}$", var.name))
    error_message = "name must be lowercase letters, numbers and hyphens, 3–31 characters."
  }
}

variable "app_base_url" {
  description = "Public HTTPS origin used for Cognito callback and logout URLs."
  type        = string

  validation {
    condition     = can(regex("^https://[^/]+$", var.app_base_url))
    error_message = "app_base_url must be an HTTPS origin without a trailing slash or path."
  }
}

variable "ec2_instance_type" {
  type    = string
  default = "t3a.small"
}

variable "db_instance_class" {
  type    = string
  default = "db.t4g.micro"
}

variable "db_allocated_storage" {
  type    = number
  default = 20

  validation {
    condition     = var.db_allocated_storage >= 20
    error_message = "db_allocated_storage must be at least 20 GiB."
  }
}

variable "db_snapshot_identifier" {
  description = "RDS snapshot ARN to restore into Virginia during cutover."
  type        = string
  default     = null
}

variable "manage_master_user_password" {
  description = "Store the RDS master password in Secrets Manager after restore."
  type        = bool
  default     = true
}
