variable "name" { type = string }
resource "aws_ecr_repository" "app" {
  name                 = var.name
  image_tag_mutability = "IMMUTABLE"
  # Disposable, isolated lab only. Destruction includes all images in this new repo.
  force_delete = true
  encryption_configuration { encryption_type = "AES256" }
  image_scanning_configuration { scan_on_push = true }
}
resource "aws_ecr_lifecycle_policy" "retain" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({ rules = [{
    rulePriority = 1, description = "Keep ten lab releases"
    selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 10 }
    action       = { type = "expire" }
  }] })
}
output "url" { value = aws_ecr_repository.app.repository_url }
output "name" { value = aws_ecr_repository.app.name }
