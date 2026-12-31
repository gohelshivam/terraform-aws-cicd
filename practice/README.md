# Terraform practice · No AWS

This folder uses Terraform's built-in `terraform_data` resource. It stores one example value on disk. No cloud login, credentials, provider downloads or billable resources are needed. Start a terminal **inside the practice folder**. Check the folder name first. Use a clean copy of this folder for every class exercise.

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out=practice.tfplan
terraform show practice.tfplan
terraform apply practice.tfplan
terraform output
terraform state list
terraform plan -detailed-exitcode
terraform destroy
```

Review the saved plan before applying. It must show only `terraform_data.release`. The last command asks for `yes` and removes the local example. Repeat the plan and apply to recreate it.

| Command | Kya karta hai |
| --- | --- |
| init | Directory ko Terraform ke liye ready karta hai. |
| fmt | Formatting check karta hai. Bina `-check` ke files format karta hai. |
| validate | Syntax aur configuration check karta hai. |
| plan | Actual changes ki preview dikhata hai. |
| show | Saved plan ya current state ka readable view deta hai. |
| apply | Reviewed plan ke changes karta hai. |
| output | Declared result dikhata hai, yahan `shipcheck-v1`. |
| state list | Terraform kin resources ko manage karta hai, woh dikhata hai. |
| destroy | Is directory ke state mein managed example hatata hai. AWS lab mein yeh real resources delete kar sakta hai. |

The second plan should show **No changes**. With `-detailed-exitcode`, 0 means no changes, 2 means there are changes and 1 means an error. This exercise was run using Terraform 1.17.3. It does not establish that your AWS permissions or resources work.
