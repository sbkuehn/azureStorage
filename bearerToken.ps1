<#
.SYNOPSIS
    Gets a bearer token from your current Azure PowerShell sign-in.

.DESCRIPTION
    Load this file with a leading dot, then call Get-AzBearerToken to build the Authorization header for any
    Azure REST call. The default token works against Azure Resource Manager. Pass https://storage.azure.com/ to
    call Blob Storage directly.

    Treat the output like a password. Anyone who has the token can act as you until the token expires.

.EXAMPLE
    . .\bearerToken.ps1
    $headers = @{ Authorization = Get-AzBearerToken }
    Invoke-RestMethod -Uri "https://management.azure.com/subscriptions?api-version=2022-12-01" -Headers $headers

.EXAMPLE
    . .\bearerToken.ps1
    Get-AzBearerToken -resourceUrl "https://storage.azure.com/"

.NOTES
    Author: Shannon Eldridge-Kuehn
    Date:   2018-12-20
    Updated: 2026-12-24
    Requirements:
        - Az PowerShell module (Az.Accounts), signed in with Connect-AzAccount
#>

<#
© 2018 Microsoft Corporation.
All rights reserved. Sample scripts/code provided herein are not supported under any Microsoft standard support program
or service. The sample scripts/code are provided AS IS without warranty of any kind. Microsoft disclaims all implied
warranties including, without limitation, any implied warranties of merchantability or of fitness for a particular purpose.
The entire risk arising out of the use or performance of the sample scripts and documentation remains with you. In no event
shall Microsoft, its authors, or anyone else involved in the creation, production, or delivery of the scripts be liable for
any damages whatsoever (including, without limitation, damages for loss of business profits, business interruption, loss of
business information, or other pecuniary loss) arising out of the use of or inability to use the sample scripts or
documentation, even if Microsoft has been advised of the possibility of such damages.
#>

function Get-AzCachedAccessToken {
    [CmdletBinding()]
    param([string]$resourceUrl = 'https://management.azure.com/')

    if (-not (Get-AzContext)) { throw "Run Connect-AzAccount before calling this function." }
    $token = (Get-AzAccessToken -ResourceUrl $resourceUrl -ErrorAction Stop -WarningAction SilentlyContinue).Token

    # Newer Az.Accounts versions return a SecureString. Older ones return plain text.
    if ($token -is [securestring]) { $token = (New-Object Net.NetworkCredential '', $token).Password }
    $token
}

function Get-AzBearerToken {
    [CmdletBinding()]
    param([string]$resourceUrl = 'https://management.azure.com/')

    'Bearer {0}' -f (Get-AzCachedAccessToken -resourceUrl $resourceUrl)
}
