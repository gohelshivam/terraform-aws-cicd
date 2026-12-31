# Privileged provisioning is separate. Neither CI role may edit IAM.
variable "bucket" { type = string }
variable "github_subject" {
  type        = string
  default     = ""
  description = "Copy the exact subject printed on the main branch. Optional for local deployments."
  validation {
    condition     = var.github_subject == "" || can(regex("^repo:[A-Za-z0-9_.-]+(@[0-9]+)?/[A-Za-z0-9_.-]+(@[0-9]+)?:ref:refs/heads/main$", var.github_subject))
    error_message = "Use the exact main branch subject. No wildcards or PR subjects."
  }
}
variable "create_oidc_provider" {
  type    = bool
  default = false
}
locals {
  enabled      = var.github_subject != ""
  account      = var.account_id
  region       = var.region
  project      = var.project
  ec2          = "arn:aws:ec2:${local.region}:${local.account}"
  ssm          = "arn:aws:ssm:${local.region}:${local.account}"
  ecr          = "arn:aws:ecr:${local.region}:${local.account}:repository/${local.project}-app"
  state        = "arn:aws:s3:::${var.bucket}/state/workload.tfstate"
  bucket       = "arn:aws:s3:::${var.bucket}"
  plans        = "${local.bucket}/plans/${local.project}/*"
  doc          = "${local.ssm}:document/${local.project}-deploy"
  target       = "${local.ssm}:parameter/${local.project}/target"
  issuer       = "token.actions.githubusercontent.com"
  provider_arn = var.create_oidc_provider && local.enabled ? aws_iam_openid_connect_provider.github[0].arn : "arn:aws:iam::${var.account_id}:oidc-provider/${local.issuer}"
  subjects = local.enabled ? {
    deploy = var.github_subject
    plan   = var.github_subject
    apply  = replace(var.github_subject, ":ref:refs/heads/main", ":environment:terraform-apply")
  } : {}
}
module "host" {
  source  = "../../terraform/modules/iam"
  name    = var.project
  ecr_arn = local.ecr
}
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_oidc_provider && local.enabled ? 1 : 0
  url            = "https://${local.issuer}"
  client_id_list = ["sts.amazonaws.com"]
  # Account-wide service. Never remove this through lab cleanup.
  lifecycle { prevent_destroy = true }
}
resource "aws_iam_role" "ci" {
  for_each             = local.subjects
  name                 = "${local.project}-${each.key}"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow", Principal = { Federated = local.provider_arn }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = { StringEquals = {
        "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        "token.actions.githubusercontent.com:sub" = each.value
      } }
    }]
  })
}
resource "aws_iam_role_policy" "deploy" {
  count = local.enabled ? 1 : 0
  name  = "DeployShipcheck"
  role  = aws_iam_role.ci["deploy"].id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = ["ecr:GetAuthorizationToken", "ssm:GetCommandInvocation", "ssm:GetConnectionStatus"], Resource = "*", Condition = { StringEquals = { "aws:RequestedRegion" = local.region } } },
    { Effect = "Allow", Action = ["ssm:GetParameter"], Resource = local.target },
    { Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:DescribeImages"], Resource = local.ecr },
    { Effect = "Allow", Action = ["ssm:SendCommand"], Resource = local.doc },
    { Effect = "Allow", Action = ["ssm:SendCommand"], Resource = "${local.ec2}:instance/*", Condition = { StringEquals = { "ssm:resourceTag/Project" = local.project } } }
  ] })
}
locals {
  reads = [
    { Effect = "Allow", Action = "ssm:DescribeParameters", Resource = "*", Condition = { StringEquals = { "aws:RequestedRegion" = local.region } } },
    { Effect = "Allow", Action = "ssm:DescribeDocumentPermission", Resource = local.doc },
    { Effect = "Allow", Action = "s3:ListBucket", Resource = local.bucket },
    { Effect = "Allow", Action = "s3:GetObject", Resource = local.state },
    { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"], Resource = "${local.state}.tflock" },
    { Effect = "Allow", Action = ["iam:GetInstanceProfile", "iam:GetRole"], Resource = [module.host.host_arn, "arn:aws:iam::${local.account}:instance-profile/${local.project}-host"] },
    { Effect = "Allow", Action = ["ec2:Describe*", "ec2:GetSecurityGroupsForVpc"], Resource = "*", Condition = { StringEquals = { "aws:RequestedRegion" = local.region } } },
    { Effect = "Allow", Action = ["ssm:DescribeDocument", "ssm:GetDocument", "ssm:GetParameter", "ssm:ListTagsForResource", "ssm:ListDocumentVersions"], Resource = [local.doc, local.target] },
    { Effect = "Allow", Action = ["ecr:DescribeRepositories", "ecr:GetLifecyclePolicy", "ecr:ListTagsForResource"], Resource = local.ecr }
  ]
  writes = [
    { Effect = "Allow", Action = ["s3:PutObject"], Resource = local.state },
    { Effect = "Allow", Action = ["s3:GetObject"], Resource = local.plans },
    { Effect = "Allow", Action = "iam:PassRole", Resource = module.host.host_arn, Condition = { StringEquals = { "iam:PassedToService" = "ec2.amazonaws.com" } } },
    { Effect = "Allow", Action = ["ecr:CreateRepository", "ecr:DeleteRepository", "ecr:PutImageScanningConfiguration", "ecr:PutImageTagMutability", "ecr:TagResource", "ecr:UntagResource", "ecr:PutLifecyclePolicy", "ecr:DeleteLifecyclePolicy"], Resource = local.ecr },
    { Effect = "Allow", Action = ["ssm:CreateDocument", "ssm:UpdateDocument", "ssm:UpdateDocumentDefaultVersion", "ssm:DeleteDocument", "ssm:AddTagsToResource", "ssm:RemoveTagsFromResource", "ssm:PutParameter", "ssm:DeleteParameter"], Resource = [local.doc, local.target] },
    { Effect = "Allow", Action = ["ec2:CreateVpc", "ec2:CreateSubnet", "ec2:CreateInternetGateway", "ec2:CreateRouteTable", "ec2:CreateSecurityGroup", "ec2:RunInstances"], Resource = ["${local.ec2}:*", "arn:aws:ec2:${local.region}::image/*", "arn:aws:ec2:${local.region}::snapshot/*"] },
    { Effect = "Allow", Action = ["ec2:CreateTags"], Resource = "${local.ec2}:*", Condition = { StringEquals = { "ec2:CreateAction" = ["CreateVpc", "CreateSubnet", "CreateInternetGateway", "CreateRouteTable", "CreateSecurityGroup", "RunInstances"] } } },
    { Effect = "Allow", Action = ["ec2:CreateTags", "ec2:DeleteTags", "ec2:ModifyVpcAttribute", "ec2:ModifySubnetAttribute", "ec2:AttachInternetGateway", "ec2:DetachInternetGateway", "ec2:CreateRoute", "ec2:ReplaceRoute", "ec2:DeleteRoute", "ec2:AssociateRouteTable", "ec2:ReplaceRouteTableAssociation", "ec2:DisassociateRouteTable", "ec2:AuthorizeSecurityGroupIngress", "ec2:RevokeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress", "ec2:RevokeSecurityGroupEgress", "ec2:ModifyInstanceAttribute", "ec2:ModifyInstanceMetadataOptions", "ec2:ModifyInstanceCreditSpecification", "ec2:ModifyVolume", "ec2:StopInstances", "ec2:StartInstances", "ec2:TerminateInstances", "ec2:DeleteSecurityGroup", "ec2:DeleteRouteTable", "ec2:DeleteSubnet", "ec2:DeleteInternetGateway", "ec2:DeleteVpc"], Resource = "${local.ec2}:*", Condition = { StringEquals = { "ec2:ResourceTag/Project" = local.project } } }
  ]
}
resource "aws_iam_role_policy" "infra" {
  for_each = local.enabled ? toset(["plan", "apply"]) : toset([])
  name     = "LabInfrastructure"
  role     = aws_iam_role.ci[each.key].id
  policy = each.key == "apply" ? jsonencode({
    Version = "2012-10-17", Statement = concat(local.reads, local.writes)
    }) : jsonencode({
    Version = "2012-10-17", Statement = concat(local.reads, [{ Effect = "Allow", Action = "s3:PutObject", Resource = local.plans }])
  })
}
output "host_profile" { value = module.host.profile }
output "github_arns" { value = { for k, r in aws_iam_role.ci : k => r.arn } }
