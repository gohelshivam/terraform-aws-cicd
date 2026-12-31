data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

# Resolve the exact pinned ID AND check publisher, OS, architecture and virtualization.
data "aws_ami" "ubuntu" {
  owners = ["099720109477"]
  filter {
    name   = "image-id"
    values = [var.ami_id]
  }
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd*/ubuntu-*-${var.ubuntu_release}-amd64-server-*"]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}
# The separate identity state owns the profile. The infra workflow cannot edit IAM.
data "aws_iam_instance_profile" "lab" {
  name = "${var.project}-host"
}
module "network" {
  source      = "./modules/network"
  name        = var.project
  az          = coalesce(var.az, sort(data.aws_availability_zones.available.names)[0])
  client_cidr = var.client_cidr
  vpc_cidr    = var.vpc_cidr
}
module "ecr" {
  source = "./modules/ecr"
  name   = "${var.project}-app"
}
locals {
  userdata = join("\n", [
    replace(file("${path.module}/../ops/bootstrap.sh"), "\r\n", "\n"),
    "install -d -m 0750 /opt/shipcheck",
    "cat >/opt/shipcheck/compose.yaml <<'COMPOSE_FILE'",
    replace(file("${path.module}/../ops/compose.ec2.yaml"), "\r\n", "\n"),
    "COMPOSE_FILE",
    "cat >/opt/shipcheck/deploy.sh <<'DEPLOY_FILE'",
    replace(file("${path.module}/../ops/deploy.sh"), "\r\n", "\n"),
    "DEPLOY_FILE",
    "chmod 0750 /opt/shipcheck/deploy.sh",
    "echo '${var.region}' > /opt/shipcheck/region",
    "echo '${module.ecr.url}' > /opt/shipcheck/repository",
    "touch /opt/shipcheck/ready", ""
  ])
}
module "ec2" {
  source        = "./modules/ec2"
  name          = var.project
  ami           = data.aws_ami.ubuntu.id
  instance_type = var.instance_type
  profile       = data.aws_iam_instance_profile.lab.name
  disk_gb       = var.disk_gb
  subnet        = module.network.subnet_id
  sg            = module.network.security_group_id
  userdata      = local.userdata
}
resource "aws_ssm_document" "deploy" {
  name            = "${var.project}-deploy"
  document_type   = "Command"
  document_format = "JSON"
  content = jsonencode({
    schemaVersion = "2.2", description = "Only run the pinned Shipcheck deploy script"
    parameters = {
      Digest   = { type = "String", allowedPattern = "^sha256:[0-9a-f]{64}$" }
      Revision = { type = "String", allowedPattern = "^[0-9a-f]{40}$" }
    }
    mainSteps = [{
      action = "aws:runShellScript", name = "deploy"
      inputs = {
        timeoutSeconds = "540"
        runCommand = [
          "set -eu",
          "for n in $(seq 1 60); do test -f /opt/shipcheck/ready && break; sleep 4; done",
          "test -f /opt/shipcheck/ready || { echo 'Check cloud-init-output.log' >&2; exit 1; }",
          "exec /opt/shipcheck/deploy.sh '{{ Digest }}' '{{ Revision }}'"
        ]
      }
    }]
  })
}
resource "aws_ssm_parameter" "target" {
  name        = "/${var.project}/target"
  description = "Non-secret deployment coordinates for this disposable lab"
  type        = "String"
  value = jsonencode({
    instance_id = module.ec2.id, repository = module.ecr.name, document = aws_ssm_document.deploy.name
  })
}
