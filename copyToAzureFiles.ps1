<#
.SYNOPSIS
    Copies a Windows Server folder to a mounted Azure file share with Robocopy.

.DESCRIPTION
    Wraps Robocopy with the thread, retry, and logging settings that suit Azure Files. Run the script as many
    times as you like, because later runs only copy what changed. Add -WhatIf to have Robocopy list the work
    without copying anything.

.PARAMETER source
    The folder to copy from.

.PARAMETER destination
    The mounted share, such as Z:\ or Z:\Finance.

.PARAMETER keepPermissions
    Copies NTFS permissions plus owner. Needs an elevated session, with the share mounted by storage account key.

.PARAMETER mirror
    Deletes anything in the destination that isn't in the source. You'll be asked to confirm.

.PARAMETER force
    Skips the -mirror confirmation.

.PARAMETER threads
    How many files to copy at once. The default is 16.

.PARAMETER logFile
    Where Robocopy writes its log. The default is copyToAzureFiles.log in the current folder.

.EXAMPLE
    .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -WhatIf

.EXAMPLE
    .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -keepPermissions

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - Windows, with the share mounted by mountAzureFiles.ps1

.LINK
    https://learn.microsoft.com/azure/storage/files/storage-files-migration-robocopy
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory=$true)]
    [string]$source,
    [Parameter(Mandatory=$true)]
    [string]$destination,
    [switch]$keepPermissions,
    [switch]$mirror,
    [switch]$force,
    [ValidateRange(1,128)]
    [int]$threads = 16,
    [string]$logFile = 'copyToAzureFiles.log'
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $source -PathType Container)) { throw "Can't find the source folder $source." }

# A trailing backslash breaks Robocopy when the path has spaces, but a drive root needs one.
$from, $to = $source, $destination | ForEach-Object { if ($_ -match '^[A-Za-z]:\\?$') { $_.TrimEnd('\') + '\' } else { $_.TrimEnd('\') } }
$log = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($logFile)

$options = @('/DCOPY:DAT', "/MT:$threads", '/R:2', '/W:1', '/NP', '/XD', 'System Volume Information', '$RECYCLE.BIN', "/UNILOG:$log")
if ($mirror) { $options += '/MIR' } else { $options += '/E' }
if ($keepPermissions) { $options += '/COPY:DATSO', '/IT', '/B' } else { $options += '/COPY:DAT' }

if ($WhatIfPreference) { $options += '/L' }
elseif ($mirror -and -not $force) {
    if (-not $PSCmdlet.ShouldContinue("Anything in $to that isn't in $from will be deleted.", 'Mirror the folder?')) { return }
}
elseif (-not $PSCmdlet.ShouldProcess($to, "Copy from $from")) { return }

robocopy $from $to @options | Out-Null
$code = $LASTEXITCODE

# Robocopy uses 0 through 7 for success. Anything from 8 up means some files didn't copy.
if ($code -ge 8) { throw "Robocopy finished with errors (exit code $code). Check $log for the files that failed." }
$result = 'Copied'
if ($WhatIfPreference) { $result = 'Preview only' }
[pscustomobject]@{ Source = $from; Destination = $to; Result = $result; ExitCode = $code; Log = $log }
