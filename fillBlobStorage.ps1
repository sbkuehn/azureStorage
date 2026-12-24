<#
.SYNOPSIS
    Fills a blob container with test files.

.DESCRIPTION
    Creates one random file with createFiles.ps1, then uploads copies under new names until the target is met.
    Only one file ever sits on your machine. Blobs land under a storage-kit/ prefix in the container.

    Signs in with your Entra ID account instead of a storage account key. Containers have no quota, which means
    nothing stops a large -targetSize except you.

.PARAMETER storageAccountName
    The name of the storage account.

.PARAMETER containerName
    The name of the blob container.

.PARAMETER targetSize
    Add this much data, such as 5GB.

.PARAMETER fileSize
    The size of each blob. The default is 100MB.

.PARAMETER accessTier
    Uploads to a specific tier: Hot, Cool, or Cold. The account's default tier is used if you skip this one.
    Cool and Cold charge an early deletion fee for blobs removed too soon, so stick with Hot for short tests.

.EXAMPLE
    .\fillBlobStorage.ps1 -storageAccountName "ststoragekit01" -containerName "data" -targetSize 5GB

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - createFiles.ps1 in the same folder
        - Az PowerShell module (Az.Storage 8.0 or later)
        - Storage Blob Data Contributor on the storage account
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory=$true)]
    [string]$storageAccountName,
    [Parameter(Mandatory=$true)]
    [string]$containerName,
    [Parameter(Mandatory=$true)]
    [ValidateRange(1,100TB)]
    [long]$targetSize,
    [ValidateRange(1KB,1TB)]
    [long]$fileSize = 100MB,
    [ValidateSet('Hot','Cool','Cold')]
    [string]$accessTier
)

$ErrorActionPreference = 'Stop'
if (-not $PSCmdlet.ShouldProcess("$storageAccountName/$containerName", "Upload $([Math]::Round($targetSize / 1GB, 2)) GB of test files")) { return }

$upload = @{
    Container = $containerName
    Context   = New-AzStorageContext -StorageAccountName $storageAccountName -UseConnectedAccount
    Force     = $true
}
if ($accessTier) { $upload.StandardBlobTier = $accessTier }

$temp = Join-Path ([IO.Path]::GetTempPath()) "storage-kit-$([guid]::NewGuid())"
$count = 0
$sent = 0L
try {
    # First pass uploads full-size files. Second pass uploads one smaller file to land right on the target.
    foreach ($size in @([Math]::Min($fileSize, $targetSize), ($targetSize % $fileSize))) {
        if ($size -eq 0 -or $sent -ge $targetSize) { continue }
        & "$PSScriptRoot/createFiles.ps1" -fileNumber 1 -fileSize $size -filePath $temp -Confirm:$false | Out-Null
        $source = (Get-ChildItem -LiteralPath $temp -File | Select-Object -First 1).FullName
        while ($targetSize - $sent -ge $size) {
            Set-AzStorageBlobContent -File $source -Blob "storage-kit/testfile-$([guid]::NewGuid()).txt" @upload | Out-Null
            $sent += $size
            $count++
            Write-Progress -Activity "Filling $containerName" -Status "$count blobs uploaded" -PercentComplete (100 * $sent / $targetSize)
        }
        Remove-Item -LiteralPath $source -Force
    }
}
finally {
    Write-Progress -Activity "Filling $containerName" -Completed
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}

[pscustomobject]@{ Container = "$storageAccountName/$containerName"; Blobs = $count; UploadedGB = [Math]::Round($sent / 1GB, 2) }
