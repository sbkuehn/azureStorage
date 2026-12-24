<#
.SYNOPSIS
    Uploads a folder to Blob Storage with raw REST calls.

.DESCRIPTION
    Sends each file with the Put Blob API, keeping the folder structure in the blob names. Good for learning how
    the API works, or for uploading from a server that can't install the Az module.

    Skip -sasKey to sign in with your Entra ID account. Pass one to upload without the Az module.

.PARAMETER storageAccountName
    The name of the storage account.

.PARAMETER containerName
    The name of the blob container.

.PARAMETER filePath
    The file or folder to upload.

.PARAMETER sasKey
    A SAS token with create plus write permission. The leading question mark is optional.

.PARAMETER blobEndpoint
    Replaces the default https://<account>.blob.core.windows.net. Use this for government clouds or the Azurite emulator.

.EXAMPLE
    .\uploadFilesRawAPI.ps1 -storageAccountName "ststoragekit01" -containerName "data" -filePath "D:\TestData"

.EXAMPLE
    .\uploadFilesRawAPI.ps1 -storageAccountName "ststoragekit01" -containerName "data" -filePath "D:\TestData" -sasKey "<SAS token>"

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2019-09-09
    Updated: 2026-12-24
    Requirements:
        - A SAS token, or bearerToken.ps1 in the same folder with the Az PowerShell module (Az.Accounts)
        - Storage Blob Data Contributor on the storage account when signing in with Entra ID

.LINK
    https://learn.microsoft.com/rest/api/storageservices/put-blob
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
    [string]$storageAccountName,
    [Parameter(Mandatory=$true)]
    [Alias('storageContainer')]
    [string]$containerName,
    [Parameter(Mandatory=$true)]
    [string]$filePath,
    [string]$sasKey,
    [string]$blobEndpoint
)

$ErrorActionPreference = 'Stop'
if (-not $blobEndpoint) { $blobEndpoint = "https://$storageAccountName.blob.core.windows.net" }
if (-not $sasKey) { . "$PSScriptRoot/bearerToken.ps1" }

# Older Windows Server versions don't offer TLS 1.2 by default.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$item = Get-Item -LiteralPath $filePath -Force
$root = $item.FullName
if (-not $item.PSIsContainer) { $root = $item.DirectoryName }
$count = 0

foreach ($file in Get-ChildItem -LiteralPath $filePath -File -Recurse -Force) {
    $name = $file.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
    if ($file.Length -gt 5000MB) {
        Write-Warning "Skipped $name. Put Blob takes files up to 5,000 MB, so use AzCopy for anything bigger."
        continue
    }
    if (-not $PSCmdlet.ShouldProcess("$containerName/$name", 'Upload')) { continue }

    # Escapes each part of the path, so spaces and symbols survive while the slashes stay put.
    $blob = ($name.Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $uri = "$($blobEndpoint.TrimEnd('/'))/$containerName/$blob"
    $headers = @{ 'x-ms-blob-type' = 'BlockBlob'; 'x-ms-version' = '2023-11-03' }
    if ($sasKey) { $uri += '?' + $sasKey.TrimStart('?') }
    else { $headers.Authorization = Get-AzBearerToken -resourceUrl 'https://storage.azure.com/' }

    Invoke-RestMethod -Uri $uri -Method Put -InFile $file.FullName -ContentType 'application/octet-stream' -Headers $headers | Out-Null
    $count++
    Write-Progress -Activity "Uploading to $containerName" -Status "$count files uploaded"
}
Write-Progress -Activity "Uploading to $containerName" -Completed

[pscustomobject]@{ Container = "$storageAccountName/$containerName"; Uploaded = $count }
