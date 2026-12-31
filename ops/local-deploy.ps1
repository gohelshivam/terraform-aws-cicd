# Called from lab.ps1 after STS identity, remote state and account checks.
$instance=$out.instance_id.value
$repo=$out.ecr_repository.value
$uri=$out.ecr_url.value
$document=$out.deployment_document.value
$registry="$account.dkr.ecr.$Region.amazonaws.com"
if ($instance -notmatch '^i-[0-9a-f]{17}$' -or $repo -ne "$Project-app" -or $document -ne "$Project-deploy" -or $uri -ne "$registry/$repo") {
  throw 'Unexpected target. Check the lab state.'
}
Invoke-LabTool 'docker' @('info','--format','{{.ServerVersion}}')
$npm=if ($env:OS -eq 'Windows_NT') {'npm.cmd'} else {'npm'}
Invoke-LabTool $npm @('ci','--ignore-scripts','--no-audit','--no-fund')
Invoke-LabTool $npm @('test')
$revision=Invoke-LabTool 'node' @('ops/revision.mjs')
if($revision -notmatch '^[0-9a-f]{40}$'){throw 'Cannot calculate local build revision.'}
$tag="local-$revision-$([guid]::NewGuid().ToString('N').Substring(0,12))"
$image="${uri}:$tag"
Invoke-LabTool 'docker' @('build','--pull','--platform','linux/amd64','--build-arg',"REVISION=$revision",'-t',$image,'.')
# Let Docker allocate a random loopback-only port, avoiding Windows port 8080 conflicts.
$cid=Invoke-LabTool 'docker' @('run','-d','--platform','linux/amd64','--read-only','--cap-drop=ALL','-e','APP_ENV=ci','-p','127.0.0.1::3000',$image)
try {
  $binding=Invoke-LabTool 'docker' @('port',$cid,'3000/tcp')
  if($binding -notmatch '^127\.0\.0\.1:\d+$'){throw 'Expected a loopback-only Docker port.'}
  for($attempt=0;$attempt -lt 40;$attempt++){
    $health=Invoke-LabTool 'docker' @('inspect','--format','{{.State.Health.Status}}',$cid)
    if ($health -eq 'healthy'){break}
    Start-Sleep 2
  }
  if($health -ne 'healthy'){throw 'Docker smoke test failed before publishing.'}
  Invoke-LabTool 'node' @('ops/smoke.js',"http://$binding",$revision,'ci')
} finally {Invoke-LabTool 'docker' @('rm','-f',$cid) | Out-Null}
Write-Host "Waiting for SSM on $instance. First boot can take several minutes."
$connected=$false
for ($attempt=0;$attempt -lt 72;$attempt++){
  try {
    $connection=Get-LabAWS @('ssm','get-connection-status','--target',$instance)
    if($connection.Status -eq 'connected'){ $connected=$true;break }
  } catch {if($attempt -eq 71){throw}}
  Start-Sleep 10
}
if(!$connected){throw 'SSM is offline. Check EC2 system log, SSM agent and profile.'}
$cfg=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
New-Item -Path $cfg -ItemType Directory | Out-Null
try {
  $pw=Invoke-LabTool 'aws' @('ecr','get-login-password','--region',$Region)
  $pw | & docker --config $cfg login --username AWS --password-stdin $registry
  if ($LASTEXITCODE -ne 0){throw 'Temporary ECR sign-in failed.'}
  $pw=$null
  Invoke-LabTool 'docker' @('--config',$cfg,'push',$image)
} finally {
  $pw=$null
  Remove-Item -LiteralPath $cfg -Recurse -Force
}
$published=Get-LabAWS @('ecr','describe-images','--repository-name',$repo,'--image-ids',"imageTag=$tag")
$digest=$published.imageDetails[0].imageDigest
if($digest -notmatch '^sha256:[0-9a-f]{64}$'){throw 'Digest missing.'}
$result=Get-LabAWS @('ssm','send-command','--instance-ids',$instance,'--document-name',$document,'--parameters',"Digest=$digest,Revision=$revision",'--timeout-seconds','180')
$command=$result.Command.CommandId
Write-Host "SSM command $command"
Start-Sleep 5
for($attempt=0;$attempt -lt 144;$attempt++){
  try {
    $inv=Get-LabAWS @('ssm','get-command-invocation','--instance-id',$instance,'--command-id',$command)
  } catch { if($attempt -gt 3){throw};Start-Sleep 5;continue }
  if($inv.Status -in @('Pending','InProgress','Delayed','Cancelling')){ Start-Sleep 5;continue }
  if($inv.Status -ne 'Success' -or !$inv.StandardOutputContent.Contains("Healthy release $revision at $digest")){
    throw "SSM deployment not verified. Check command $command in Systems Manager Run Command history."
  }
  Write-Host "EC2 verified revision $revision at $digest"
  Invoke-LabTool 'node' @('ops/smoke.js',$out.url.value,$revision,'ec2')
  Write-Host "Open $($out.url.value)"
  return
}
throw 'SSM timed out. Check Run Command history before retrying.'
