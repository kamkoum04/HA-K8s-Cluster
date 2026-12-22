variable "do_token" {
  description = "DigitalOcean API token"
  type        = string
  sensitive   = true
}
variable "ssh_key_id" {
  description = "ID of an SSH key in your DigitalOcean account (doctl compute ssh-key list --format ID,Name)"
  type        = number
}
variable "region" {
  default = "fra1"
}
variable "master_count" {
  default = 3
}
variable "worker_count" {
  default = 2
}
