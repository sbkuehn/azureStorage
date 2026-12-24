<#
.SYNOPSIS
    Fills a Windows Server drive to a chosen level with test files.

.DESCRIPTION
    Works out how much space to use, then calls createFiles.ps1 to use exactly that much. Files land in a
    storage-kit folder on the drive. Use this to prove that disk alerts, quotas, or cleanup jobs really fire.

    Any drive letter works, including a file share mapped with mountAzureFiles.ps1.
    The Windows system drive is refused unless you add -allowSystemDrive, because a full C: can take a server down.

.PARAMETER path
    A drive or folder, such as D:\ or D:\Data.

.PARAMETER targetPercent
    Fill until the drive is this percent full. The limit is 95.

.PARAMETER leaveFreeGB
    Fill until only this many GB are free.

.PARAMETER fileSize
    The size of each file. The default is 1GB.

.PARAMETER fast
    Reserves the space without writing data. Best on a local NTFS drive.

.PARAMETER allowSystemDrive
    Lets the script fill the Windows system drive.

.EXAMPLE
    .\fillDrive.ps1 -path D:\ -targetPercent 90 -fast -WhatIf

    Shows how much would be written without writing anything.

.EXAMPLE
    .\fillDrive.ps1 -path D:\ -targetPercent 90 -fast

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - createFiles.ps1 in the same folder
        - Run on the server that owns the drive
#>

[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName='Percent')]
param(
    [Parameter(Mandatory=$true)]
    [string]$path,
    [Parameter(Mandatory=$true, ParameterSetName='Percent')]
    [ValidateRange(1,95)]
    [int]$targetPercent,
    [Parameter(Mandatory=$true, ParameterSetName='LeaveFree')]
    [ValidateRange(1,1000000)]
    [double]$leaveFreeGB,
    [ValidateRange(1MB,4TB)]
    [long]$fileSize = 1GB,
    [switch]$fast,
    [switch]$allowSystemDrive
)

$ErrorActionPreference = 'Stop'
$fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($path)
if ($fullPath.StartsWith('\\')) { throw "Windows can't report free space for a UNC path. Map a drive letter first, then try again." }

$drive = New-Object IO.DriveInfo $fullPath
if (-not $drive.IsReady) { throw "$($drive.Name) isn't ready." }
if ($env:SystemDrive -and $drive.Name.TrimEnd('\') -eq $env:SystemDrive -and -not $allowSystemDrive) {
    throw "$($drive.Name) is the Windows system drive. Add -allowSystemDrive if you really mean to fill that one."
}

$total = $drive.TotalSize
$free = $drive.AvailableFreeSpace
if ($PSCmdlet.ParameterSetName -eq 'Percent') { $toWrite = [long]($total * $targetPercent / 100) - ($total - $free) }
else { $toWrite = $free - [long]($leaveFreeGB * 1GB) }

if ($toWrite -le 0) {
    Write-Warning "$($drive.Name) is already past that level ($([Math]::Round(100 * ($total - $free) / $total, 1))% used). Nothing to write."
    return
}

$folder = Join-Path $fullPath 'storage-kit'
if (-not $PSCmdlet.ShouldProcess($folder, "Write $([Math]::Round($toWrite / 1GB, 2)) GB of test files")) { return }

$fullFiles = [Math]::Floor($toWrite / $fileSize)
$remainder = $toWrite % $fileSize
$shared = @{ filePath = $folder; fast = $fast; Confirm = $false }
if ($fullFiles -gt 0) { & "$PSScriptRoot/createFiles.ps1" -fileNumber $fullFiles -fileSize $fileSize @shared | Out-Null }
if ($remainder -gt 0) { & "$PSScriptRoot/createFiles.ps1" -fileNumber 1 -fileSize $remainder @shared | Out-Null }

$drive = New-Object IO.DriveInfo $fullPath
[pscustomobject]@{
    Path        = $folder
    WrittenGB   = [Math]::Round($toWrite / 1GB, 2)
    FreeGB      = [Math]::Round($drive.AvailableFreeSpace / 1GB, 2)
    PercentUsed = [Math]::Round(100 * ($drive.TotalSize - $drive.AvailableFreeSpace) / $drive.TotalSize, 1)
}
