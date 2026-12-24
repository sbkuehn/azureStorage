<#
.SYNOPSIS
    Fills an Azure file share with test files over HTTPS, with no mounted drive needed.

.DESCRIPTION
    Creates one random file with createFiles.ps1, then uploads copies under new names until the target is met.
    Only one file ever sits on your machine, so a laptop can fill a multi-TB share. Files land in a storage-kit
    folder on the share.

    Signs in with your Entra ID account instead of a storage account key. Since traffic goes over port 443, this
    works from networks that block SMB port 445.

.PARAMETER resourceGroup
    The resource group that holds the storage account.

.PARAMETER storageAccountName
    The name of the storage account.

.PARAMETER shareName
    The name of the file share.

.PARAMETER targetPercent
    Fill until the share reaches this percent of its quota.

.PARAMETER targetSize
    Add this much data, such as 5GB.

.PARAMETER fileSize
    The size of each file. The default is 100MB.

.EXAMPLE
    .\fillAzureFiles.ps1 -resourceGroup "rg-storage-kit" -storageAccountName "ststoragekit01" `
                         -shareName "files" -targetPercent 85 -WhatIf

.EXAMPLE
    .\fillAzureFiles.ps1 -resourceGroup "rg-storage-kit" -storageAccountName "ststoragekit01" `
                         -shareName "files" -targetSize 5GB

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - createFiles.ps1 in the same folder
        - Az PowerShell module (Az.Storage 8.0 or later)
        - Reader on the storage account
        - Storage File Data Privileged Contributor on the storage account
#>

[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Size')]
param(
    [Parameter(Mandatory=$true)]
    [string]$resourceGroup,
    [Parameter(Mandatory=$true)]
    [string]$storageAccountName,
    [Parameter(Mandatory=$true)]
    [string]$shareName,
    [Parameter(Mandatory=$true, ParameterSetName='Percent')]
    [ValidateRange(1,100)]
    [int]$targetPercent,
    [Parameter(Mandatory=$true, ParameterSetName='Size')]
    [ValidateRange(1,100TB)]
    [long]$targetSize,
    [ValidateRange(1KB,1TB)]
    [long]$fileSize = 100MB
)

$ErrorActionPreference = 'Stop'
$share = Get-AzRmStorageShare -ResourceGroupName $resourceGroup -StorageAccountName $storageAccountName -Name $shareName -GetShareUsage
$quota = [long]$share.QuotaGiB * 1GB
$used = [long]$share.ShareUsageBytes

if ($PSCmdlet.ParameterSetName -eq 'Percent') { $toWrite = [long]($quota * $targetPercent / 100) - $used }
else { $toWrite = $targetSize }

if ($toWrite -le 0) {
    Write-Warning "$shareName is already at $([Math]::Round(100 * $used / $quota, 1))% of its quota. Nothing to write."
    return
}
if ($used + $toWrite -gt $quota) {
    throw "$shareName has $([Math]::Round(($quota - $used) / 1GB, 2)) GB left under its quota, which is less than you asked for. Lower -targetSize or raise the quota."
}
if (-not $PSCmdlet.ShouldProcess("$storageAccountName/$shareName", "Upload $([Math]::Round($toWrite / 1GB, 2)) GB of test files")) { return }

$context = New-AzStorageContext -StorageAccountName $storageAccountName -UseConnectedAccount -EnableFileBackupRequestIntent
if (-not (Get-AzStorageFile -ShareName $shareName -Path 'storage-kit' -Context $context -ErrorAction SilentlyContinue)) {
    New-AzStorageDirectory -ShareName $shareName -Path 'storage-kit' -Context $context | Out-Null
}

$temp = Join-Path ([IO.Path]::GetTempPath()) "storage-kit-$([guid]::NewGuid())"
$count = 0
$sent = 0L
try {
    # First pass uploads full-size files. Second pass uploads one smaller file to land right on the target.
    foreach ($size in @([Math]::Min($fileSize, $toWrite), ($toWrite % $fileSize))) {
        if ($size -eq 0 -or $sent -ge $toWrite) { continue }
        & "$PSScriptRoot/createFiles.ps1" -fileNumber 1 -fileSize $size -filePath $temp -Confirm:$false | Out-Null
        $source = (Get-ChildItem -LiteralPath $temp -File | Select-Object -First 1).FullName
        while ($toWrite - $sent -ge $size) {
            Set-AzStorageFileContent -ShareName $shareName -Source $source -Path "storage-kit/testfile-$([guid]::NewGuid()).txt" `
                -Context $context -Force | Out-Null
            $sent += $size
            $count++
            Write-Progress -Activity "Filling $shareName" -Status "$count files uploaded" -PercentComplete (100 * $sent / $toWrite)
        }
        Remove-Item -LiteralPath $source -Force
    }
}
finally {
    Write-Progress -Activity "Filling $shareName" -Completed
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}

[pscustomobject]@{
    Share        = "$storageAccountName/$shareName"
    Files        = $count
    UploadedGB   = [Math]::Round($sent / 1GB, 2)
    PercentUsed  = [Math]::Round(100 * ($used + $sent) / $quota, 1)
}
