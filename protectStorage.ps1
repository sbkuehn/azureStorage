<#
.SYNOPSIS
    Turns on soft delete for blobs, containers, and file shares.

.DESCRIPTION
    Soft delete keeps deleted data around for a set number of days, which gives you time to undo a mistake. For
    file shares, only a deleted share can come back. A single deleted file needs a snapshot or backup.

    You pay for deleted data until the retention period ends.

.PARAMETER resourceGroup
    The resource group that holds the storage account.

.PARAMETER storageAccountName
    The name of the storage account.

.PARAMETER days
    How long to keep deleted data. The default is 7.

.EXAMPLE
    .\protectStorage.ps1 -resourceGroup "rg-storage-kit" -storageAccountName "ststoragekit01" -days 14

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - Az PowerShell module (Az.Storage)
        - Storage Account Contributor on the storage account
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory=$true)]
    [string]$resourceGroup,
    [Parameter(Mandatory=$true)]
    [string]$storageAccountName,
    [ValidateRange(1,365)]
    [int]$days = 7
)

$ErrorActionPreference = 'Stop'
$account = Get-AzStorageAccount -ResourceGroupName $resourceGroup -Name $storageAccountName
if (-not $PSCmdlet.ShouldProcess($storageAccountName, "Turn on soft delete for $days days")) { return }

$target = @{ ResourceGroupName = $resourceGroup; StorageAccountName = $storageAccountName }
$blobs = $account.Kind -ne 'FileStorage'
$shares = $account.Kind -notin 'BlockBlobStorage', 'BlobStorage'

if ($blobs) {
    Enable-AzStorageBlobDeleteRetentionPolicy @target -RetentionDays $days | Out-Null
    Enable-AzStorageContainerDeleteRetentionPolicy @target -RetentionDays $days | Out-Null
}
if ($shares) {
    Update-AzStorageFileServiceProperty @target -EnableShareDeleteRetentionPolicy $true -ShareRetentionDays $days | Out-Null
}

[pscustomobject]@{ StorageAccount = $storageAccountName; Days = $days; BlobsAndContainers = $blobs; FileShares = $shares }
