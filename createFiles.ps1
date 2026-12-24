<#
.SYNOPSIS
    Creates test files on a local folder, a Windows Server share, or a mounted Azure file share.

.DESCRIPTION
    Every other fill script in the kit calls this one. By default each file holds random data, which means
    compression and deduplication can't shrink the results. Files are named testfile-<guid>, a pattern
    cleanUp.ps1 uses to find them later.

.PARAMETER fileNumber
    How many files to create.

.PARAMETER fileSize
    The size of each file. PowerShell understands 10KB, 5MB, or 2GB, with no quotes.

.PARAMETER filePath
    The folder to write to. The folder is created if needed. A trailing backslash is optional.

.PARAMETER maxFileSize
    Makes each file a random size between fileSize and this value.

.PARAMETER extension
    One or more extensions, picked at random for each file. Only the name changes, so a .docx won't open in Word.

.PARAMETER folders
    Spreads the files across this many subfolders.

.PARAMETER maxAgeDays
    Backdates each file by a random number of days, up to this value. Handy for testing archive or cleanup rules.

.PARAMETER fast
    Reserves the space without writing any data. Best on a local NTFS drive, where even 1 TB takes seconds.

.EXAMPLE
    .\createFiles.ps1 -fileNumber 100 -fileSize 1MB -filePath "D:\TestData"

.EXAMPLE
    .\createFiles.ps1 -fileNumber 500 -fileSize 10KB -maxFileSize 20MB -filePath "\\server\share\TestData" `
                      -extension .docx,.xlsx,.pdf -folders 12 -maxAgeDays 730

    Builds something closer to a real department share.

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2019-09-08
    Updated: 2026-12-24
    Requirements:
        - Write access to the target folder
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
    [ValidateRange(1,10000000)]
    [int]$fileNumber,
    [Parameter(Mandatory=$true)]
    [ValidateRange(1,4TB)]
    [long]$fileSize,
    [Parameter(Mandatory=$true)]
    [string]$filePath,
    [ValidateRange(1,4TB)]
    [long]$maxFileSize,
    [string[]]$extension = '.txt',
    [ValidateRange(0,10000)]
    [int]$folders = 0,
    [ValidateRange(0,36500)]
    [int]$maxAgeDays = 0,
    [switch]$fast
)

$ErrorActionPreference = 'Stop'
if (-not $maxFileSize) { $maxFileSize = $fileSize }
if ($maxFileSize -lt $fileSize) { throw "maxFileSize must be the same as fileSize or larger." }

# Turns relative paths into full ones, since .NET doesn't follow PowerShell's current folder.
$root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($filePath)
if (-not $PSCmdlet.ShouldProcess($root, "Create $fileNumber test files")) { return }

$targets = @($root)
if ($folders -gt 0) { $targets = 1..$folders | ForEach-Object { Join-Path $root ('testfolder-{0:d4}' -f $_) } }
$targets | ForEach-Object { [IO.Directory]::CreateDirectory($_) | Out-Null }

$random = New-Object Random
$buffer = New-Object byte[] 4MB
$totalBytes = 0L

for ($i = 1; $i -le $fileNumber; $i++) {
    $size = $fileSize + [long]($random.NextDouble() * ($maxFileSize - $fileSize))
    $ext = '.' + ($extension[$random.Next($extension.Count)]).TrimStart('.')
    $file = Join-Path $targets[($i - 1) % $targets.Count] "testfile-$([guid]::NewGuid())$ext"

    $done = $false
    $stream = [IO.File]::Create($file)
    try {
        if ($fast) { $stream.SetLength($size) }
        else {
            # Writes in 4 MB pieces, so a 100 GB file doesn't need 100 GB of memory.
            for ($left = $size; $left -gt 0; $left -= $chunk) {
                $chunk = [int][Math]::Min($left, $buffer.Length)
                $random.NextBytes($buffer)
                $stream.Write($buffer, 0, $chunk)
            }
        }
        $stream.Flush()
        $done = $true
    }
    finally {
        try { $stream.Dispose() }
        finally { if (-not $done) { [IO.File]::Delete($file) } }
    }

    if ($maxAgeDays -gt 0) {
        $date = (Get-Date).AddDays(-$random.NextDouble() * $maxAgeDays)
        [IO.File]::SetCreationTime($file, $date)
        [IO.File]::SetLastWriteTime($file, $date)
    }
    $totalBytes += $size
    if ($i % 50 -eq 0 -or $size -ge 100MB) {
        Write-Progress -Activity "Creating files in $root" -Status "$i of $fileNumber" -PercentComplete (100 * $i / $fileNumber)
    }
}
Write-Progress -Activity "Creating files in $root" -Completed

[pscustomobject]@{ Path = $root; Files = $fileNumber; TotalGB = [Math]::Round($totalBytes / 1GB, 3) }
