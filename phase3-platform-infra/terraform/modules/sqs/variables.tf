variable "name" {
  description = "Project/stack name"
  type        = string
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
}
