#Requires -Version 5.1
<#
.SYNOPSIS
    Security utility functions: password generation and JWT token creation.
.DESCRIPTION
    Get-SecurePassword  - Generates a random password by shuffling a character pool.
    New-JwtToken        - Creates HMAC-signed JWT tokens (HS256/HS384/HS512).
#>

function Get-SecurePassword {
    <#
    .SYNOPSIS
        Generates a random 21-character password by shuffling a character pool.
    .PARAMETER Length
        Number of characters to return. Default: 21.
    .EXAMPLE
        Get-SecurePassword
    .EXAMPLE
        Get-SecurePassword -Length 32
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Function generates a value without changing system state')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [ValidateRange(1, 128)]
        [int]$Length = 21
    )

    $pool = '~!@#$%^&*_-+=|\\(){}[<]:;>,.?/0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
    ($pool.ToCharArray() | Sort-Object { Get-Random })[0..($Length - 1)] -join ''
}

function New-JwtToken {
    <#
    .SYNOPSIS
        Creates a signed JSON Web Token (JWT) using HMAC-SHA algorithms.
    .PARAMETER Algorithm
        Signing algorithm: HS256, HS384, or HS512. Default: HS256.
    .PARAMETER Issuer
        The 'iss' claim value (your API key or app identifier).
    .PARAMETER SecretKey
        The shared secret used to sign the token.
    .PARAMETER ValidForSeconds
        Token lifetime in seconds. Default: 300 (5 minutes).
    .PARAMETER TokenType
        JWT type header ('typ'). Default: 'JWT'.
    .EXAMPLE
        New-JwtToken -Issuer 'myapp' -SecretKey 'supersecret'
    .EXAMPLE
        New-JwtToken -Algorithm HS512 -Issuer $apiKey -SecretKey $apiSecret -ValidForSeconds 60
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [ValidateSet('HS256', 'HS384', 'HS512')]
        [string]$Algorithm = 'HS256',

        [Parameter(Mandatory)]
        [string]$Issuer,

        [Parameter(Mandatory)]
        [string]$SecretKey,

        [int]$ValidForSeconds = 300,

        [string]$TokenType = 'JWT'
    )

    # Build Unix expiry timestamp
    $exp = [int][double]::Parse(
        (Get-Date -Date ((Get-Date).AddSeconds($ValidForSeconds).ToUniversalTime()) -UFormat %s)
    )

    $headerJson  = @{ alg = $Algorithm; typ = $TokenType } | ConvertTo-Json -Compress
    $payloadJson = @{ iss = $Issuer;    exp = $exp        } | ConvertTo-Json -Compress

    # URL-safe Base64 encoding
    $encodeSegment = {
        param([string]$s)
        [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($s)).TrimEnd('=').Replace('+', '-').Replace('/', '_')
    }

    $headerB64  = & $encodeSegment $headerJson
    $payloadB64 = & $encodeSegment $payloadJson
    $toBeSigned = "$headerB64.$payloadB64"

    $hmac = switch ($Algorithm) {
        'HS256' { New-Object System.Security.Cryptography.HMACSHA256 }
        'HS384' { New-Object System.Security.Cryptography.HMACSHA384 }
        'HS512' { New-Object System.Security.Cryptography.HMACSHA512 }
    }
    $hmac.Key = [System.Text.Encoding]::UTF8.GetBytes($SecretKey)

    $sigBytes = $hmac.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($toBeSigned))
    $sigB64   = [Convert]::ToBase64String($sigBytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')

    return "$toBeSigned.$sigB64"
}

Export-ModuleMember -Function @(
    'Get-SecurePassword',
    'New-JwtToken'
)
