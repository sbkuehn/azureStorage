<#
.SYNOPSIS
    Restores soft-deleted blobs that were deleted within a date range.

.DESCRIPTION
    Finds the deleted blobs in a container, narrows the list by date, then restores each one. Run with -WhatIf
    first to see the list.

    Accounts with blob versioning turned on work differently. There, you restore a blob by promoting a previous
    version, so this script skips anything that has a version ID.

.PARAMETER storageAccountName
    The name of the storage account.

.PARAMETER containerName
    The name of the blob container.

.PARAMETER startDate
    Restore blobs deleted on or after this date. The default is 7 days ago.

.PARAMETER endDate
    Restore blobs deleted before this date. The default is now.

.PARAMETER prefix
    Only restore blobs whose names start with this text.

.EXAMPLE
    .\retrieveSoftDeleteBlob.ps1 -storageAccountName "ststoragekit01" -containerName "data" -WhatIf

.EXAMPLE
    .\retrieveSoftDeleteBlob.ps1 -storageAccountName "ststoragekit01" -containerName "data" `
                                 -startDate "2026-12-01" -endDate "2026-12-02" -prefix "invoices/"

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2021-06-14
    Updated: 2026-12-24
    Requirements:
        - Az PowerShell module (Az.Storage 8.0 or later)
        - Storage Blob Data Contributor on the storage account
        - Soft delete turned on before the blobs were deleted (see protectStorage.ps1)
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory=$true)]
    [string]$storageAccountName,
    [Parameter(Mandatory=$true)]
    [string]$containerName,
    [datetime]$startDate = (Get-Date).AddDays(-7),
    [datetime]$endDate = (Get-Date),
    [string]$prefix
)

$ErrorActionPreference = 'Stop'
$search = @{
    Container      = $containerName
    Context        = New-AzStorageContext -StorageAccountName $storageAccountName -UseConnectedAccount
    IncludeDeleted = $true
}
if ($prefix) { $search.Prefix = $prefix }

$from = $startDate.ToUniversalTime()
$to = $endDate.ToUniversalTime()
$deleted = @(Get-AzStorageBlob @search | Where-Object {
    $when = $_.ListBlobProperties.Properties.DeletedOn
    $_.IsDeleted -and -not $_.SnapshotTime -and -not $_.VersionId -and
    $when -and $when.UtcDateTime -ge $from -and $when.UtcDateTime -lt $to
})
Write-Host "Found $($deleted.Count) deleted blobs in that date range."

foreach ($blob in $deleted) {
    if ($PSCmdlet.ShouldProcess($blob.Name, 'Restore')) {
        $blob.BlobBaseClient.Undelete() | Out-Null
        [pscustomobject]@{ Restored = $blob.Name; DeletedOn = $blob.ListBlobProperties.Properties.DeletedOn }
    }
}
