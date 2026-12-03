variable "name" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  type = string
}

variable "instance_class" {
  type = string
}

variable "allocated_storage" {
  type = number
}

variable "snapshot_identifier" {
  description = "Optional RDS snapshot to restore during a regional migration."
  type        = string
  default     = null
}

variable "manage_master_user_password" {
  description = "Let RDS rotate and store the master password in Secrets Manager."
  type        = bool
  default     = true
}
