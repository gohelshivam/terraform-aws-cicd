# Run in Windows PowerShell 5.1+ or PowerShell 7. No credentials go to files.
[CmdletBinding()]
param(
  [Parameter(Position=0,Mandatory=$true)]
  [ValidateSet('check','setup','plan','apply','status','deploy','verify','github','destroy','change-ip','remove-identity')]
  [string]$Action,
  [string]$ProfileName='shipcheck',
  [string]$Region='ap-south-1',
  [ValidatePattern('^[a-z][a-z0-9-]{2,20}-lab$')][string]$Project='shipcheck-tf-lab',
  [string]$ClientCidr,
  [ValidateSet('26.04','24.04')][string]$Ubuntu='26.04',
  [string]$Subject,
  [switch]$CreateOidc
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
if ($PSVersionTable.PSVersion.Major -ge 7) { $PSNativeCommandUseErrorActionPreference=$false }
function Invoke-LabTool([string]$Program,[string[]]$Arguments) {
  & $Program @Arguments
  if ($LASTEXITCODE -ne 0) {throw "$Program failed ($LASTEXITCODE). Read the error above and stop here."}
}
function Invoke-LabTerraform([string]$Dir,[string[]]$Arguments) {
  Invoke-LabTool 'terraform' (@("-chdir=$Dir") + $Arguments)
}
function Get-LabAWS([string[]]$Arguments) {
  $result=Invoke-LabTool 'aws' ($Arguments+@('--no-cli-pager','--output','json'))
  if ($result) { ($result -join [Environment]::NewLine) | ConvertFrom-Json }
}
function Save-LabJson([string]$Path,$Value) {
  $json=$Value | ConvertTo-Json -Depth 8
  [IO.File]::WriteAllText((Join-Path $PSScriptRoot $Path),$json,[Text.UTF8Encoding]::new($false))
}
function Get-Reviewer {
  $network=$ClientCidr
  if (!$network) {
    $ip=(Invoke-RestMethod -Uri 'https://checkip.amazonaws.com' -TimeoutSec 15).Trim()
    $network="$ip/32"
  }
  if ($network -notmatch '^(\d{1,3}\.){3}\d{1,3}/32$' -or $network -eq '0.0.0.0/32') {
    throw 'Supply -ClientCidr YOUR_PUBLIC_IPV4/32'
  }
  return $network
}
function Initialize-LabRoot([string]$Dir,[string]$Key) {
  $arguments=@('init','-lockfile=readonly','-input=false')
  if ($Key) {
    $backend="bucket = `"$bucket`"`nregion = `"$Region`"`nkey = `"state/$Key.tfstate`"`nallowed_account_ids = [`"$account`"]`n"
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot "$Dir/local.tfbackend"),$backend,[Text.UTF8Encoding]::new($false))
    $arguments+='-backend-config=local.tfbackend'
  }
  Invoke-LabTerraform $Dir $arguments
  Invoke-LabTerraform $Dir @('validate')
}
function Confirm-Lab([string]$Text) {
  if ((Read-Host "Type $Text to continue") -cne $Text) {throw 'Cancelled.'}
}
function Show-GitHubSettings {
  $outputs= (Invoke-LabTerraform 'bootstrap/identity' @('output','-json','github_arns')) | ConvertFrom-Json
  if (!$outputs.PSObject.Properties['deploy']) {throw 'OIDC roles not configured.'}
  Write-Host "LAB_REGION = $Region"
  Write-Host "LAB_TARGET_PARAMETER = /$Project/target"
  Write-Host "LAB_STATE_BUCKET = $bucket"
  Write-Host "LAB_INPUTS_JSON = $($settings|ConvertTo-Json -Compress)"
  Write-Host "LAB_DEPLOY_ROLE_ARN = $($outputs.deploy)"
  Write-Host "LAB_PLAN_ROLE_ARN = $($outputs.plan)"
  Write-Host "LAB_APPLY_ROLE_ARN = $($outputs.apply)"
  Write-Host 'LAB_DEPLOY_ENABLED = false  (change to true after checking outputs)'
}
$keys=@('AWS_ACCESS_KEY_ID','AWS_SECRET_ACCESS_KEY','AWS_SESSION_TOKEN','AWS_PROFILE','AWS_DEFAULT_PROFILE','AWS_REGION','AWS_DEFAULT_REGION','AWS_PAGER','TF_WORKSPACE','TF_DATA_DIR')
$before=@{}
foreach($key in $keys){$before[$key]=[Environment]::GetEnvironmentVariable($key,'Process')}
Push-Location $PSScriptRoot
try {
  foreach($key in $keys){[Environment]::SetEnvironmentVariable($key,$null,'Process')}
  $env:AWS_PAGER=''
  if ($Action -eq 'check') {
    Invoke-LabTool 'aws' @('--version')
    Invoke-LabTool 'node' @('--version')
    $npm=if ($env:OS -eq 'Windows_NT') {'npm.cmd'} else {'npm'}
    Invoke-LabTool $npm @('ci','--ignore-scripts','--no-audit','--no-fund')
    Invoke-LabTool $npm @('test')
    Invoke-LabTool 'docker' @('compose','config','--quiet')
    Invoke-LabTool 'docker' @('compose','-f','ops/compose.ec2.yaml','config','--quiet')
    Invoke-LabTool 'terraform' @('version')
    Invoke-LabTool 'terraform' @('fmt','-recursive','-check')
    foreach($dir in @('bootstrap/state','bootstrap/identity','terraform')){
      $env:TF_DATA_DIR=Join-Path $PSScriptRoot ".local/check/$dir"
      Invoke-LabTerraform $dir @('init','-backend=false','-input=false','-lockfile=readonly')
      Invoke-LabTerraform $dir @('validate')
      if (Test-Path "$dir/tests"){Invoke-LabTerraform $dir @('test')}
    }
    Write-Host 'Local checks passed. No AWS API resources requested.'
    return
  }
  $config='terraform/terraform.tfvars.json'
  $idRoot='bootstrap/identity'
  $idSettings="$idRoot/terraform.tfvars.json"
  if (Test-Path $config) {
    $settings=Get-Content -Raw $config | ConvertFrom-Json
    $Project=$settings.project
    $Region=$settings.region
    $Ubuntu=$settings.ubuntu_release
  } elseif ($Action -ne 'setup') { throw 'Run .\lab.ps1 setup first in your original project folder.' }
  if ($Project -notmatch '^[a-z][a-z0-9-]{2,20}-lab$' -or $Region -notmatch '^[a-z]{2}-[a-z]+-[0-9]+$') {throw 'Invalid local project or region.'}
  $env:AWS_REGION=$Region
  $env:AWS_DEFAULT_REGION=$Region
  # Credentials stay in this PowerShell process and its children. Restore on exit.
  $lease=Get-LabAWS @('configure','export-credentials','--profile',$ProfileName,'--format','process')
  if (!$lease.PSObject.Properties['SessionToken'] -or !$lease.SessionToken) {throw 'Use a temporary aws login or Identity Center profile.'}
  $env:AWS_ACCESS_KEY_ID=$lease.AccessKeyId
  $env:AWS_SECRET_ACCESS_KEY=$lease.SecretAccessKey
  $env:AWS_SESSION_TOKEN=$lease.SessionToken
  $lease=$null
  $who=Get-LabAWS @('sts','get-caller-identity')
  $account=[string]$who.Account
  if ($account -notmatch '^[0-9]{12}$' -or $who.Arn -match ':root$'){throw 'Use a non-root AWS lab identity.'}
  Write-Host "Account $account  Region $Region  Lab $Project"
  if ((Test-Path $config) -and $settings.account_id -ne $account){throw 'Account changed. Stop and check the AWS profile.'}
  $bucket="$Project-$account-$Region-tf"
  if($Action -eq 'setup') {
    if (!(Test-Path $config)) {
      $cidr=Get-Reviewer
      $param="/aws/service/canonical/ubuntu/server/$Ubuntu/stable/current/amd64/hvm/ebs-gp3/ami-id"
      $ami=(Get-LabAWS @('ssm','get-parameter','--name',$param)).Parameter.Value
      if($ami -notmatch '^ami-[a-f0-9]{17}$'){throw 'No Canonical AMI returned. Check Region.'}
      $imgs=Get-LabAWS @('ec2','describe-images','--image-ids',$ami,'--owners','099720109477')
      if ($imgs.Images.Count -ne 1 -or $imgs.Images[0].Architecture -ne 'x86_64'){throw 'Unexpected AMI owner or CPU.'}
      $settings=[pscustomobject]@{project=$Project;region=$Region;account_id=$account;ami_id=$ami;ubuntu_release=$Ubuntu;client_cidr=$cidr}
      Save-LabJson $config $settings
    }
    Save-LabJson 'bootstrap/state/terraform.tfvars.json' @{project=$Project;region=$Region;account_id=$account}
    if (!(Test-Path $idSettings)) {Save-LabJson $idSettings @{project=$Project;region=$Region;account_id=$account;bucket=$bucket}}
    Write-Host "Setup creates a versioned state bucket and EC2 IAM profile. Review both plans. No VM yet."
    Initialize-LabRoot 'bootstrap/state' ''
    Invoke-LabTerraform 'bootstrap/state' @('apply','-lock-timeout=3m')
    if((Invoke-LabTerraform 'bootstrap/state' @('output','-raw','state_bucket')) -ne $bucket){throw 'Wrong backend bucket.'}
    Initialize-LabRoot $idRoot 'identity'
    Invoke-LabTerraform $idRoot @('apply','-lock-timeout=3m')
    Initialize-LabRoot 'terraform' 'workload'
    Write-Host 'Setup completed. Run .\lab.ps1 plan.'
    return
  }
  if($Action -eq 'github'){
    if($Subject -notmatch '^repo:[a-zA-Z0-9_.-]+(@[0-9]+)?/[a-zA-Z0-9_.-]+(@[0-9]+)?:ref:refs/heads/main$'){throw 'Supply -Subject with exact main branch repo subject, no token.'}
    $previous=Get-Content -Raw $idSettings|ConvertFrom-Json
    $managed=$CreateOidc.IsPresent -or ($previous.PSObject.Properties['create_oidc_provider'] -and $previous.create_oidc_provider)
    Save-LabJson $idSettings @{project=$Project;region=$Region;account_id=$account;bucket=$bucket;github_subject=$Subject;create_oidc_provider=$managed}
    Initialize-LabRoot $idRoot 'identity'
    Invoke-LabTerraform $idRoot @('apply','-lock-timeout=3m')
    Show-GitHubSettings
    return
  }
  if($Action -eq 'change-ip'){
    $settings.client_cidr=Get-Reviewer
    if(Test-Path 'terraform/lab.tfplan'){ Remove-Item -LiteralPath 'terraform/lab.tfplan' }
    Save-LabJson $config $settings
    Write-Host 'Inputs updated. Run plan and apply again. Update LAB_INPUTS_JSON when using CI.'
    return
  }
  Initialize-LabRoot 'terraform' 'workload'
  switch ($Action) {
    'plan' {
      Invoke-LabTerraform 'terraform' @('plan','-lock-timeout=3m','-out=lab.tfplan')
      Write-Host 'Review the plan. Only this lab should appear.'
    }
    'apply' {
      if (!(Test-Path 'terraform/lab.tfplan')){throw 'Run plan first.'}
      Invoke-LabTerraform 'terraform' @('show','lab.tfplan')
      Confirm-Lab "APPLY $Project"
      Invoke-LabTerraform 'terraform' @('apply','-lock-timeout=3m','lab.tfplan')
      Remove-Item -LiteralPath 'terraform/lab.tfplan'
      Invoke-LabTerraform 'terraform' @('output')
    }
    'status' {
      Invoke-LabTerraform 'terraform' @('state','list')
      Invoke-LabTerraform 'terraform' @('output')
    }
    'deploy' {
      $out=Invoke-LabTerraform 'terraform' @('output','-json') | ConvertFrom-Json
      . (Join-Path $PSScriptRoot 'ops/local-deploy.ps1')
    }
    'verify' {
      $out=Invoke-LabTerraform 'terraform' @('output','-json') | ConvertFrom-Json
      $health=Invoke-RestMethod -Uri $out.health_url.value -TimeoutSec 10
      if($health.status -ne 'ok'){throw 'HTTP health check failed.'}
      Invoke-LabTool 'node' @('ops/smoke.js',$out.url.value,$health.revision,'ec2')
      Write-Host $out.url.value
    }
    'destroy' {
      Write-Warning "This deletes the dedicated workload including its lab ECR images. Keep your old stack and state bucket."
      Invoke-LabTerraform 'terraform' @('state','list')
      Confirm-Lab "DESTROY $Project"
      Invoke-LabTerraform 'terraform' @('destroy','-lock-timeout=3m')
      if(Test-Path 'terraform/lab.tfplan'){ Remove-Item -LiteralPath 'terraform/lab.tfplan' }
    }
    'remove-identity' {
      if (Invoke-LabTerraform 'terraform' @('state','list')) {throw 'Destroy the workload first.'}
      Initialize-LabRoot $idRoot 'identity'
      $id=Get-Content -Raw $idSettings|ConvertFrom-Json
      $destroyArgs=@('destroy','-lock-timeout=3m')
      if ($id.PSObject.Properties['create_oidc_provider'] -and $id.create_oidc_provider){
        Write-Warning 'Retaining the protected OIDC provider. Inspect the targeted IAM plan before approving.'
        $destroyArgs+=@('-target=aws_iam_role_policy.deploy','-target=aws_iam_role_policy.infra','-target=aws_iam_role.ci','-target=module.host')
      }
      Confirm-Lab "REMOVE IAM $Project"
      Invoke-LabTerraform $idRoot $destroyArgs
      Invoke-LabTerraform $idRoot @('state','list')
    }
  }
} finally {
  foreach($key in $keys){[Environment]::SetEnvironmentVariable($key,$before[$key],'Process')}
  Pop-Location
}
