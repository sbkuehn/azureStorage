<#
.SYNOPSIS
    Checks that two folders match after a copy or migration.

.DESCRIPTION
    Compares names plus sizes by default. Add -hash to compare the contents too, which means reading every file
    on both sides. Only problems are returned, so no output means a clean copy.

.PARAMETER source
    The original folder.

.PARAMETER destination
    The copy, such as a mounted Azure file share.

.PARAMETER hash
    Compares a SHA-256 hash of each file.

.EXAMPLE
    .\compareFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -hash

.EXAMPLE
    .\compareFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" | Export-Csv .\differences.csv -NoTypeInformation

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2026-12-24
    Requirements:
        - Read access to both folders
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$source,
    [Parameter(Mandatory=$true)]
    [string]$destination,
    [switch]$hash
)

function Get-FileTable($path) {
    $root = (Get-Item -LiteralPath $path -Force -ErrorAction Stop).FullName
    $table = @{}
    foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse -Force) {
        $table[$file.FullName.Substring($root.Length).TrimStart('\', '/')] = $file
    }
    $table
}

$from = Get-FileTable $source
$to = Get-FileTable $destination
$problems = 0

foreach ($name in $from.Keys | Sort-Object) {
    $status = $null
    if (-not $to.ContainsKey($name)) { $status = 'Missing from destination' }
    elseif ($from[$name].Length -ne $to[$name].Length) { $status = 'Different size' }
    elseif ($hash) {
        $a = (Get-FileHash -LiteralPath $from[$name].FullName -Algorithm SHA256).Hash
        $b = (Get-FileHash -LiteralPath $to[$name].FullName -Algorithm SHA256).Hash
        if (-not $a -or -not $b) { $status = "Couldn't read" }
        elseif ($a -ne $b) { $status = 'Different contents' }
    }
    if ($status) { $problems++; [pscustomobject]@{ Status = $status; File = $name } }
}
foreach ($name in $to.Keys | Sort-Object) {
    if (-not $from.ContainsKey($name)) { $problems++; [pscustomobject]@{ Status = 'Only in destination'; File = $name } }
}

Write-Host "Checked $($from.Count) files. Found $problems differences."
