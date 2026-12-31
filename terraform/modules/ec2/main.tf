variable "name" { type = string }
variable "ami" { type = string }
variable "instance_type" { type = string }
variable "profile" { type = string }
variable "disk_gb" { type = number }
variable "subnet" { type = string }
variable "sg" { type = string }
variable "userdata" { type = string }

# One public address. No keypair, no inbound SSH. Control plane uses SSM.
resource "aws_instance" "web" {
  ami                         = var.ami
  instance_type               = var.instance_type
  iam_instance_profile        = var.profile
  subnet_id                   = var.subnet
  vpc_security_group_ids      = [var.sg]
  associate_public_ip_address = true
  user_data                   = var.userdata
  user_data_replace_on_change = true
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  credit_specification { cpu_credits = "standard" }
  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.disk_gb
    encrypted             = true
    delete_on_termination = true
    tags                  = { Name = "${var.name}-root", Project = var.name }
  }
  tags = { Name = "${var.name}-web", Project = var.name }
  lifecycle {
    precondition {
      condition     = length(base64encode(var.userdata)) <= 21844
      error_message = "Reduce EC2 cloud-init below the raw 16 KiB limit."
    }
  }
}
output "id" { value = aws_instance.web.id }
output "ip" { value = aws_instance.web.public_ip }
