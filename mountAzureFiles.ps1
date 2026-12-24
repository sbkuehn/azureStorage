<#
.SYNOPSIS
    Maps an Azure file share to a drive letter on Windows.

.DESCRIPTION
    Checks that SMB port 445 is open first, since a blocked port is the usual reason a mount fails. The drive
    reconnects after a restart.

    By default the storage account key is saved in Windows Credential Manager. That's fine for a lab. Use
    -useIdentity in production, once identity-based access is set up on the storage account.

.PARAMETER storageAccountName
    The name of the storage account.

.PARAMETER shareName
    The name of the file share.

.PARAMETER resourceGroup
    The resource group that holds the storage account. Not needed with -useIdentity.

.PARAMETER useIdentity
    Mounts with your Windows sign-in instead of the storage account key.

.PARAMETER driveLetter
    The drive letter to use. The default is Z.

.PARAMETER endpointSuffix
    Change this for government clouds. The default is file.core.windows.net.

.EXAMPLE
    .\mountAzureFiles.ps1 -resourceGroup "rg-storage-kit" -storageAccountName "ststoragekit01" -shareName "files"

.EXAMPLE
    .\mountAzureFiles.ps1 -storageAccountName "ststoragekit01" -shareName "files" -driveLetter S -useIdentity

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - Windows 10, Windows Server 2016, or later
        - Outbound TCP 445 to Azure
        - Az PowerShell module (Az.Storage) with Storage Account Contributor, unless you use -useIdentity
        - Run without elevation if you want the drive to show in File Explorer
#>

[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Key')]
param(
    [Parameter(Mandatory=$true)]
    [string]$storageAccountName,
    [Parameter(Mandatory=$true)]
    [string]$shareName,
    [Parameter(Mandatory=$true, ParameterSetName='Key')]
    [string]$resourceGroup,
    [Parameter(Mandatory=$true, ParameterSetName='Identity')]
    [switch]$useIdentity,
    [ValidatePattern('^[D-Zd-z]$')]
    [string]$driveLetter = 'Z',
    [string]$endpointSuffix = 'file.core.windows.net'
)

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw "This script needs Windows. Use fillAzureFiles.ps1 to reach the share from a Mac or Linux." }
if (Get-PSDrive -Name $driveLetter -ErrorAction SilentlyContinue) { throw "${driveLetter}: is already in use. Pick another letter with -driveLetter." }

$server = "$storageAccountName.$endpointSuffix"
if (-not (Test-NetConnection -ComputerName $server -Port 445 -InformationLevel Quiet -WarningAction SilentlyContinue)) {
    throw "Can't reach $server on port 445. Many internet providers block SMB, so try a VPN or a private endpoint. fillAzureFiles.ps1 works over port 443 instead."
}
if (-not $PSCmdlet.ShouldProcess("\\$server\$shareName", "Map to ${driveLetter}:")) { return }

if (-not $useIdentity) {
    $key = (Get-AzStorageAccountKey -ResourceGroupName $resourceGroup -Name $storageAccountName)[0].Value
    cmdkey "/add:$server" "/user:localhost\$storageAccountName" "/pass:$key" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Windows couldn't save the credential for $server." }
}

New-PSDrive -Name $driveLetter -PSProvider FileSystem -Root "\\$server\$shareName" -Persist -Scope Global
