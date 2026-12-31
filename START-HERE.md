# Shipcheck | Antigravity se pehla AWS deploy

**Pehle isi file ko padho.** Ye aapki Shipcheck Node.js app ka Terraform edition hai. Local deploy ke liye GitHub login, Git clone, SSH key aur manual EC2 launch ki zaroorat nahi hai. Aapka purana EC2 aur ECR alag rehna chahiye.

## 1 · Folder confirm karo

ZIP ko Windows mein **Extract All** karo. Extracted `shipcheck` folder ko apne already open folder mein rakho. Agar same naam ka folder hai to uske upar copy mat karo. Docker Desktop ko Linux containers mode mein start karo. Antigravity → Terminal → New Terminal → PowerShell.

```powershell
Get-Location
Test-Path .\lab.ps1
```

`True` aaye to yahi ruk kar agla section follow karo. Agar `False` aaye aur neeche wali command `True` dikhaye, tabhi subfolder mein jao.

```powershell
Test-Path .\shipcheck\lab.ps1
Set-Location .\shipcheck
```

Agar dono False hain, `Get-ChildItem` se extracted folder dekho aur us tak jao. Har command usi folder se chalao jahan `lab.ps1` aur `package.json` dono hain. Commands ek-ek karke chalao. Error aaye to pehle use fix karo.

## 2 · Laptop check karo

```powershell
aws --version
node --version
terraform version
docker version
docker compose version
.\lab.ps1 check
```

Node 24, AWS CLI v2, Terraform 1.17.3 ya newer 1.x aur Docker Compose v2-compatible CLI use karo. Check mein dependencies install hoti hain, app tests aur Compose validation chalte hain, Terraform plugins download hote hain aur mock plans test hote hain. Ye step AWS resources create nahi karta. Pehli baar download bada ho sakta hai. PowerShell 7 recommended hai.

Agar Windows downloaded scripts ko block kare, pehle dono scripts review karo. Trusted copy ke liye hi ye chalao. Company policy ho to admin se baat karo.

```powershell
Unblock-File -LiteralPath .\lab.ps1
Unblock-File -LiteralPath .\ops\local-deploy.ps1
```

## 3 · AWS mein login karo

Approved sandbox account use karo. Account ke root user se project mat chalao. Profile ka local naam `shipcheck` hai. Agar ye naam pehle se kisi aur account ke liye use hota hai, alag profile name chuno. Har AWS command mein `--profile` aur har cloud script command mein `-ProfileName` usi naam ka use karo.

**A. Personal IAM user ya federated console login** — AWS CLI 2.32.0+ aur administrator se `SignInLocalDevelopmentAccess` permission chahiye. Browser open hoga. Sahi AWS account select karo.

```powershell
aws configure set region ap-south-1 --profile shipcheck
aws login --profile shipcheck
```

**B. Company IAM Identity Center (SSO)** — agar company ne SSO diya hai to sirf ye option follow karo. Start URL aur SSO region company ka hoga. Account aur lab role select karo. CLI default region mein `ap-south-1` aur output mein `json` rakho.

```powershell
aws configure sso --profile shipcheck
aws sso login --profile shipcheck
aws configure set region ap-south-1 --profile shipcheck
```

Tools installed hone se AWS permissions automatically nahi milti. Sign-in ke alawa state bucket, IAM lab role aur EC2 profile, VPC, EC2, ECR, SSM aur role pass karne ki permission chahiye. Permissions ka breakdown [deployment guide](docs/DEPLOY.md) mein hai. AWS access keys, password, private keys ya session token chat, code, GitHub ya screenshots mein kabhi mat bhejo.

## 4 · Region aur ID check karo

```powershell
aws configure get region --profile shipcheck
aws sts get-caller-identity --profile shipcheck --query Account --output text
aws sts get-caller-identity --profile shipcheck --query Arn --output text
```

| Value | Matlab |
| --- | --- |
| `ap-south-1` | AWS Mumbai. AWS Console mein bhi yahi region select karo. |
| Account | Sahi 12-digit AWS account number verify karo. Console ke top-right account menu mein bhi milta hai. |
| Arn | Aap kis user ya role se login hue ho. `:root` na ho. |
| Access Key ID | Credentials ka ek part. Is project ko permanent access key create karne ki zaroorat nahi hai. |
| `ami-…` | Ubuntu image ID. Setup isko khud select karke pin karta hai. |
| `i-…` | Naye server ki EC2 instance ID. Apply successful hone ke baad milegi. |

Account ya region galat ho to yahin stop karo. Default project `shipcheck-tf-lab` hai. Agar isi naam ka doosra lab hai, first setup par `-Project shivam-demo-lab` jaisa unique naam use karo.

## 5 · State aur permission setup

**Yahan se real AWS resources create ho sakte hain aur charges lag sakte hain.** Pehle AWS Budgets mein apni limit ka alert set karo. Alert spending ko automatically stop nahi karta. EC2, public IPv4, EBS, S3, ECR aur data transfer ka bill aa sakta hai. Lab traffic mein sensitive data mat use karo. Website test ke liye HTTP hai.

```powershell
.\lab.ps1 setup
```

Setup aapka public IPv4 checkip.amazonaws.com se leta hai. Sirf us IPv4 ko HTTP permission milegi. Default Ubuntu 26.04 LTS amd64 hai. Pehle S3 bucket ka plan, phir EC2 IAM role/profile ka plan dekho. Sahi account aur sirf lab resources ho tab har prompt par `yes` likho. Yahan EC2 launch nahi hota. `bootstrap/state/terraform.tfstate` ko encrypted private backup mein rakho. Is folder ko delete mat karo.

Agar region mein 26.04 ka SSM parameter sach mein unavailable ho aur pehli setup file abhi generate nahi hui hai to `.\lab.ps1 setup -Ubuntu 24.04` use kar sakte ho. AccessDenied par Ubuntu badalne ke bajay permission fix karo. Public IP lookup fail ho to `-ClientCidr` ke saath apna public IPv4 aur `/32` do. Private Wi-Fi address kaam nahi karega.

## 6 · Terraform se naya EC2 launch karo

```powershell
.\lab.ps1 plan
```

Plan mein VPC, subnet, gateway, route table, security group, EC2, ECR, SSM document aur target check karo. Pehli baar purani resources ka replacement ya deletion aaye to apply mat karo. Naya server default `t3.micro`, encrypted 12 GiB gp3 aur public IPv4 use karta hai. Koi SSH port ya key pair nahi hai.

```powershell
.\lab.ps1 apply
```

Review ke baad prompt par `APPLY shipcheck-tf-lab` type karo. Agar project name change kiya hai to screen par diya exact phrase type karo. Terraform infra banayega. AWS Console → Mumbai → EC2 → Instances mein `shipcheck-tf-lab-web` dekho. **Launch instance button dabane ki zaroorat nahi hai.**

```powershell
.\lab.ps1 status
```

`instance_id`, `public_ip`, `url` aur `health_url` dekho. Abhi container deploy hona baaki hai. Sirf EC2 Running dekhkar website ready assume mat karo.

## 7 · App deploy aur test karo

```powershell
.\lab.ps1 deploy
```

Docker local image banayega, random loopback port pe test karega, ECR mein push karega aur Systems Manager (SSM) se EC2 par Compose chalayega. First boot mein kuch minutes lag sakte hain. Successful deploy ke baad terminal ka `Open http://…` URL apne browser mein kholo. Port 8080 add mat karo.

```powershell
.\lab.ps1 verify
.\lab.ps1 plan
```

Verify mein `PASS /health` aur `PASS /api/hello` dekho. Dobara plan par `No changes` expected hai. Agar diff aaye to uska reason check karo. Fresh plan banaye bina kisi saved plan ko baad mein apply mat karo.

## 8 · Agar error aaye

| Problem | Kya karo |
| --- | --- |
| `aws login` invalid choice | AWS CLI v2 update karo. `Get-Command aws -All` se duplicate purane installs check karo. |
| Expired credentials | Usi profile se dobara login karo aur Account check karo. `export-credentials` ka output kabhi paste mat karna. |
| AccessDenied | Denied action aur lab ARN admin ko do. Full admin access enable mat karo. Partial setup ke baad same original folder aur account se setup repeat karo. |
| Docker daemon connect nahi hota | Docker Desktop mein Linux engine running hone tak wait karo. |
| SSM offline | EC2 ke status checks, role, internet route aur Systems Manager → Fleet Manager dekho. SSM online ho to Session Manager mein `sudo tail -n 80 /var/log/cloud-init-output.log` dekho. Logs share karne se pehle sensitive values hide karo. |
| Browser timeout, SSM successful | Wi-Fi/VPN se IP badla ho sakta hai. `.\lab.ps1 change-ip`, phir `plan` aur review karke `apply`. GitHub variables mein bhi latest inputs rakho. |
| IP badla after stop/start | Fresh plan aur apply se outputs refresh karo. Latest URL use karo. |
| Terraform lock | Dusri run khatam hone do. Lock/state manually delete mat karo. |
| Terraform validate/test error | First failing file, line aur error dekho. Jab tak fix na ho, cloud setup mat karo. |

[GitHub CI/CD aur screenshots](docs/DEPLOY.md) baad mein follow karo. [Cleanup](docs/CLEANUP.md) padhkar lab delete karo jab demonstration complete ho jaye. Existing working project ko untouched rakho.

[CLI login](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sign-in.html) · [SSO](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sso.html) · [Account ID](https://docs.aws.amazon.com/cli/latest/reference/sts/get-caller-identity.html) · [Ubuntu AMI lookup](https://ubuntu.com/aws/docs/aws-how-to/instances/find-ubuntu-images/) · [AWS pricing calculator](https://calculator.aws/)
