<#
Create (idempotent) or delete the S3 backup bucket with the AWS CLI.

Why not aws_s3_bucket: the AWS provider reads the Object Lock configuration of every bucket
(s3:GetBucketObjectLockConfiguration) on create and on every refresh, and the AWS Academy
Learner Lab SCP explicitly denies that action. All other bucket settings (versioning, encryption,
public access block, ownership, lifecycle 30 days, TLS-only policy) stay normal Terraform resources.
See docs/adr/0002-s3-bucket-via-cli-lab-scp.md.

Runs on Windows PowerShell 5.1 ("PowerShell") and PowerShell 7 on Linux ("pwsh").
Credentials: environment variables only. Prints no secrets.

Usage:
  ./s3_bucket.ps1 -Action create -Bucket <name> -Region <region> -Prefix <prefix>
  ./s3_bucket.ps1 -Action delete -Bucket <name> -Region <region>
#>
param(
  [Parameter(Mandatory = $true)][ValidateSet('create', 'delete')][string]$Action,
  [Parameter(Mandatory = $true)][string]$Bucket,
  [Parameter(Mandatory = $true)][string]$Region,
  [string]$Prefix = ''
)
# 'Continue': in Windows PowerShell 5.1, redirecting a native command's stderr under 'Stop'
# throws even on success. Every aws call is checked through $LASTEXITCODE instead.
$ErrorActionPreference = 'Continue'

function Test-Bucket {
  aws s3api head-bucket --bucket $Bucket --region $Region 2>$null | Out-Null
  return ($LASTEXITCODE -eq 0)
}

function Invoke-Aws {
  param([string[]]$AwsArgs)
  & aws @AwsArgs
  if ($LASTEXITCODE -ne 0) { throw "aws $($AwsArgs[0]) $($AwsArgs[1]) failed with exit code $LASTEXITCODE" }
}

$tmp = [System.IO.Path]::GetTempFileName()
try {
  if ($Action -eq 'create') {
    if (-not $Prefix) { throw '-Prefix is required for create' }
    if (Test-Bucket) {
      Write-Output "bucket $Bucket already exists: taking it under management, nothing deleted"
    } else {
      if ($Region -eq 'us-east-1') {
        Invoke-Aws @('s3api', 'create-bucket', '--bucket', $Bucket, '--region', $Region)
      } else {
        Invoke-Aws @('s3api', 'create-bucket', '--bucket', $Bucket, '--region', $Region,
          '--create-bucket-configuration', "LocationConstraint=$Region")
      }
      Invoke-Aws @('s3api', 'wait', 'bucket-exists', '--bucket', $Bucket, '--region', $Region)
      Write-Output "created bucket $Bucket"
    }
    $tags = @{ TagSet = @(
        @{ Key = 'Name'; Value = "$Prefix-backups" },
        @{ Key = 'Project'; Value = $Prefix },
        @{ Key = 'ManagedBy'; Value = 'terraform' }
      ) } | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($tmp, $tags)
    Invoke-Aws @('s3api', 'put-bucket-tagging', '--bucket', $Bucket, '--region', $Region,
      '--tagging', "file://$tmp")
    Write-Output "tagged bucket $Bucket"
  } else {
    if (-not (Test-Bucket)) { Write-Output "bucket $Bucket does not exist"; exit 0 }
    # a versioned bucket can only be deleted after every object version and delete marker is gone
    foreach ($kind in @('Versions', 'DeleteMarkers')) {
      while ($true) {
        $json = aws s3api list-object-versions --bucket $Bucket --region $Region --max-items 500 `
          --query "$kind[].{Key:Key,VersionId:VersionId}" --output json
        if ($LASTEXITCODE -ne 0) { throw "list-object-versions failed" }
        $text = ($json | Out-String).Trim()
        if (-not $text -or $text -eq 'null' -or $text -eq '[]') { break }
        [System.IO.File]::WriteAllText($tmp, "{`"Objects`": $text, `"Quiet`": true}")
        Invoke-Aws @('s3api', 'delete-objects', '--bucket', $Bucket, '--region', $Region,
          '--delete', "file://$tmp")
      }
    }
    Invoke-Aws @('s3api', 'delete-bucket', '--bucket', $Bucket, '--region', $Region)
    Write-Output "deleted bucket $Bucket"
  }
} finally {
  Remove-Item -Force $tmp -ErrorAction SilentlyContinue
}
