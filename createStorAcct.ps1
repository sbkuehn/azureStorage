<#
.SYNOPSIS
    Creates a storage account, with an optional blob container and file share.

.DESCRIPTION
    Creates the resource group if needed, then a storage account that requires TLS 1.2, only accepts HTTPS, and
    blocks anonymous blob access. Add -assignRoles to give yourself the data roles the rest of the kit needs.

.PARAMETER resourceGroup
    The resource group to create or reuse.

.PARAMETER location
    The Azure region, such as eastus.

.PARAMETER storageAccountName
    A globally unique name, 3 to 24 characters, lowercase letters or numbers only.

.PARAMETER sku
    The redundancy option. The default is Standard_LRS. Others include Standard_ZRS, Standard_GRS, Standard_RAGRS,
    Standard_GZRS, Standard_RAGZRS, Premium_LRS, and Premium_ZRS.

.PARAMETER kind
    StorageV2 (default), BlockBlobStorage for premium blobs, or FileStorage for premium file shares.

.PARAMETER containerName
    Creates a blob container with this name.

.PARAMETER shareName
    Creates a file share with this name.

.PARAMETER shareQuotaGiB
    The size limit for the share. The default is 100, which also caps what a runaway fill can cost you.

.PARAMETER assignRoles
    Gives the signed-in user Storage Blob Data Contributor plus Storage File Data Privileged Contributor.

.EXAMPLE
    .\createStorAcct.ps1 -resourceGroup "rg-storage-kit" -location "eastus" -storageAccountName "ststoragekit01" `
                         -containerName "data" -shareName "files" -assignRoles

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2019-11-14
    Updated: 2026-12-24
    Requirements:
        - Az PowerShell module (Az.Storage, Az.Resources)
        - Contributor on the subscription or resource group
        - Owner or User Access Administrator for -assignRoles
#>

<#
© 2019 Microsoft Corporation.
All rights reserved. Sample scripts/code provided herein are not supported under any Microsoft standard support program
or service. The sample scripts/code are provided AS IS without warranty of any kind. Microsoft disclaims all implied
warranties including, without limitation, any implied warranties of merchantability or of fitness for a particular purpose.
The entire risk arising out of the use or performance of the sample scripts and documentation remains with you. In no event
shall Microsoft, its authors, or anyone else involved in the creation, production, or delivery of the scripts be liable for
any damages whatsoever (including, without limitation, damages for loss of business profits, business interruption, loss of
business information, or other pecuniary loss) arising out of the use of or inability to use the sample scripts or
documentation, even if Microsoft has been advised of the possibility of such damages.
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory=$true)]
    [Alias('rG')]
    [string]$resourceGroup,
    [Parameter(Mandatory=$true)]
    [string]$location,
    [Parameter(Mandatory=$true)]
    [Alias('storAcctName')]
    [ValidatePattern('^[a-z0-9]{3,24}$')]
    [string]$storageAccountName,
    [string]$sku = 'Standard_LRS',
    [ValidateSet('StorageV2','BlockBlobStorage','FileStorage')]
    [string]$kind = 'StorageV2',
    [string]$containerName,
    [string]$shareName,
    [ValidateRange(1,262144)]
    [int]$shareQuotaGiB = 100,
    [switch]$assignRoles
)

$ErrorActionPreference = 'Stop'
if ($containerName -and $kind -eq 'FileStorage') { throw "FileStorage accounts only hold file shares. Use StorageV2 for a container." }
if ($shareName -and $kind -eq 'BlockBlobStorage') { throw "BlockBlobStorage accounts only hold blobs. Use StorageV2 or FileStorage for a share." }
if (-not $PSCmdlet.ShouldProcess("$resourceGroup/$storageAccountName", "Create $kind storage account in $location")) { return }

if (-not (Get-AzResourceGroup -Name $resourceGroup -ErrorAction SilentlyContinue)) {
    New-AzResourceGroup -Name $resourceGroup -Location $location | Out-Null
}

$account = New-AzStorageAccount -ResourceGroupName $resourceGroup `
    -Name $storageAccountName `
    -Location $location `
    -SkuName $sku `
    -Kind $kind `
    -MinimumTlsVersion TLS1_2 `
    -EnableHttpsTrafficOnly $true `
    -AllowBlobPublicAccess $false

if ($containerName) {
    New-AzRmStorageContainer -ResourceGroupName $resourceGroup -StorageAccountName $storageAccountName -Name $containerName | Out-Null
}
if ($shareName) {
    New-AzRmStorageShare -ResourceGroupName $resourceGroup -StorageAccountName $storageAccountName -Name $shareName -QuotaGiB $shareQuotaGiB | Out-Null
}
if ($assignRoles) {
    $me = (Get-AzADUser -SignedIn).Id
    foreach ($role in 'Storage Blob Data Contributor', 'Storage File Data Privileged Contributor') {
        New-AzRoleAssignment -ObjectId $me -RoleDefinitionName $role -Scope $account.Id | Out-Null
    }
    Write-Warning "New role assignments can take up to 10 minutes to work. Wait a bit if the next script says you're not authorized."
}

[pscustomobject]@{
    ResourceGroup  = $resourceGroup
    StorageAccount = $storageAccountName
    Kind           = $kind
    Sku            = $sku
    Container      = $containerName
    Share          = $shareName
}
