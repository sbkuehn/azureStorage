<#
.SYNOPSIS
    Deletes the test files this kit created. Nothing else is touched.

.DESCRIPTION
    Finds files that match the kit's testfile-<guid> naming pattern, shows you the total, then asks before deleting.
    Works on a folder, an Azure file share, or a blob container.

    If soft delete is on, deleted blobs still count toward your bill until the retention period ends.

.PARAMETER path
    A local folder, server share, or mounted drive. Subfolders are included.

.PARAMETER storageAccountName
    The name of the storage account.

.PARAMETER shareName
    Cleans up what fillAzureFiles.ps1 uploaded to this share.

.PARAMETER containerName
    Cleans up what fillBlobStorage.ps1 uploaded to this container.

.EXAMPLE
    .\cleanUp.ps1 -path D:\ -WhatIf

.EXAMPLE
    .\cleanUp.ps1 -storageAccountName "ststoragekit01" -shareName "files"

.EXAMPLE
    .\cleanUp.ps1 -storageAccountName "ststoragekit01" -containerName "data" -Confirm:$false

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - Delete access to the folder, or the same roles the fill scripts need
#>

[CmdletBinding(SupportsShouldProcess, ConfirmImpact='High', DefaultParameterSetName='Path')]
param(
    [Parameter(Mandatory=$true, ParameterSetName='Path')]
    [string]$path,
    [Parameter(Mandatory=$true, ParameterSetName='Share')]
    [Parameter(Mandatory=$true, ParameterSetName='Container')]
    [string]$storageAccountName,
    [Parameter(Mandatory=$true, ParameterSetName='Share')]
    [string]$shareName,
    [Parameter(Mandatory=$true, ParameterSetName='Container')]
    [string]$containerName
)

$ErrorActionPreference = 'Stop'
$pattern = '(^|/)testfile-[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\.'

switch ($PSCmdlet.ParameterSetName) {
    'Path' {
        $where = (Get-Item -LiteralPath $path -Force).FullName
        # Folders you can't open, such as System Volume Information, are skipped.
        $found = Get-ChildItem -LiteralPath $where -Filter 'testfile-*' -File -Recurse -Force -ErrorAction SilentlyContinue
        $remove = { param($file) Remove-Item -LiteralPath $file.FullName -Force -Confirm:$false }
    }
    'Share' {
        $where = "$storageAccountName/$shareName/storage-kit"
        $context = New-AzStorageContext -StorageAccountName $storageAccountName -UseConnectedAccount -EnableFileBackupRequestIntent
        $folder = Get-AzStorageFile -ShareName $shareName -Path 'storage-kit' -Context $context
        $found = Get-AzStorageFile -ShareDirectoryClient $folder.ShareDirectoryClient -Context $context -ExcludeExtendedInfo
        $remove = { param($file) Remove-AzStorageFile -ShareName $shareName -Path "storage-kit/$($file.Name)" -Context $context -Confirm:$false }
    }
    'Container' {
        $where = "$storageAccountName/$containerName/storage-kit"
        $context = New-AzStorageContext -StorageAccountName $storageAccountName -UseConnectedAccount
        $found = Get-AzStorageBlob -Container $containerName -Prefix 'storage-kit/testfile-' -Context $context
        $remove = { param($file) Remove-AzStorageBlob -Container $containerName -Blob $file.Name -Context $context -Force -Confirm:$false }
    }
}

$files = @($found | Where-Object { $_.Name -match $pattern })
$sizeGB = [Math]::Round(($files | Measure-Object -Property Length -Sum).Sum / 1GB, 2)
if ($files.Count -eq 0) { Write-Host "No kit files found in $where."; return }
if (-not $PSCmdlet.ShouldProcess($where, "Delete $($files.Count) test files ($sizeGB GB)")) { return }

$count = 0
foreach ($file in $files) {
    & $remove $file
    $count++
    if ($count % 50 -eq 0) { Write-Progress -Activity "Cleaning up $where" -Status "$count of $($files.Count)" -PercentComplete (100 * $count / $files.Count) }
}
Write-Progress -Activity "Cleaning up $where" -Completed

# Clears out the kit's own folders, but only the empty ones.
if ($PSCmdlet.ParameterSetName -eq 'Path') {
    $files | ForEach-Object { $_.DirectoryName } | Sort-Object -Unique -Descending |
        Where-Object { (Split-Path $_ -Leaf) -match '^(testfolder-\d+|storage-kit)$' -and -not (Get-ChildItem -LiteralPath $_ -Force) } |
        ForEach-Object { Remove-Item -LiteralPath $_ -Force -Confirm:$false }
}

[pscustomobject]@{ Location = $where; Deleted = $count; FreedGB = $sizeGB }
