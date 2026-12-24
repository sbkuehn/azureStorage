<#
.SYNOPSIS
    Shows how full your storage accounts and file shares are.

.DESCRIPTION
    Lists each storage account with its used capacity, followed by each file share with its usage against quota.
    Covers one storage account, one resource group, or the whole subscription.

    Account capacity comes from Azure Monitor, which can run up to a day behind. File share usage is much fresher,
    so trust the share rows right after a fill.

.PARAMETER resourceGroup
    Limits the report to one resource group.

.PARAMETER storageAccountName
    Limits the report to one storage account. Needs -resourceGroup too.

.EXAMPLE
    .\storageReport.ps1 | Format-Table

.EXAMPLE
    .\storageReport.ps1 -resourceGroup "rg-storage-kit" | Export-Csv .\storage.csv -NoTypeInformation

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - Az PowerShell module (Az.Storage, Az.Monitor)
        - Reader on the storage accounts
#>

[CmdletBinding()]
param(
    [string]$resourceGroup,
    [string]$storageAccountName
)

$ErrorActionPreference = 'Stop'
if ($storageAccountName -and -not $resourceGroup) { throw "Add -resourceGroup when you use -storageAccountName." }

$search = @{}
if ($resourceGroup) { $search.ResourceGroupName = $resourceGroup }
if ($storageAccountName) { $search.Name = $storageAccountName }

foreach ($account in Get-AzStorageAccount @search) {
    $name = $account.StorageAccountName
    $usedGB = $null
    try {
        $metric = Get-AzMetric -ResourceId $account.Id -MetricName 'UsedCapacity' -AggregationType Average -TimeGrain 01:00:00 `
            -StartTime (Get-Date).AddDays(-1) -EndTime (Get-Date) -WarningAction SilentlyContinue
        $latest = $metric.Data | Where-Object { $null -ne $_.Average } | Select-Object -Last 1
        if ($latest) { $usedGB = [Math]::Round($latest.Average / 1GB, 2) }
    }
    catch { Write-Warning "Couldn't read the capacity metric for ${name}: $($_.Exception.Message)" }
    [pscustomobject]@{ Type = 'Account'; Account = $name; Share = $null; UsedGB = $usedGB; QuotaGB = $null; PercentUsed = $null }

    if ($account.Kind -in 'BlobStorage', 'BlockBlobStorage') { continue }
    $target = @{ ResourceGroupName = $account.ResourceGroupName; StorageAccountName = $name }
    try {
        foreach ($item in Get-AzRmStorageShare @target) {
            $share = Get-AzRmStorageShare @target -Name $item.Name -GetShareUsage
            $percent = $null
            if ($share.QuotaGiB) { $percent = [Math]::Round(100 * $share.ShareUsageBytes / ($share.QuotaGiB * 1GB), 1) }
            [pscustomobject]@{
                Type        = 'Share'
                Account     = $name
                Share       = $share.Name
                UsedGB      = [Math]::Round($share.ShareUsageBytes / 1GB, 2)
                QuotaGB     = $share.QuotaGiB
                PercentUsed = $percent
            }
        }
    }
    catch { Write-Warning "Couldn't read the file shares in ${name}: $($_.Exception.Message)" }
}
