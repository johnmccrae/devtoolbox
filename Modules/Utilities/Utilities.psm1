#Requires -Version 5.1
<#
.SYNOPSIS
    General-purpose utility functions.
.DESCRIPTION
    Get-Weather         - Current conditions via OpenWeatherMap API.
    Confirm-ValidUrl    - Validates one or more URLs against an RFC-compliant regex.
    Get-PublicIPAddress - Returns the machine's current public IP address.
    Get-RandomExcuse    - Generates a random humorous excuse (for entertainment).
#>

function Get-Weather {
    <#
    .SYNOPSIS
        Retrieves current weather conditions for a ZIP code via the OpenWeatherMap API.
    .PARAMETER ZipCode
        Postal/ZIP code of the location (e.g. '94103').
    .PARAMETER Country
        Two-letter ISO country code (e.g. 'us', 'gb').
    .PARAMETER ApiToken
        Your OpenWeatherMap API key. Get one free at https://home.openweathermap.org/api_keys
    .EXAMPLE
        Get-Weather -ZipCode '94103' -Country 'us' -ApiToken $env:OWM_API_KEY
    .OUTPUTS
        PSCustomObject with City, Sunrise, Sunset, TempF, Condition, WindSpeed.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ZipCode,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Country,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ApiToken
    )

    $Country = $Country.ToLower()
    $url = "https://api.openweathermap.org/data/2.5/weather?zip=$ZipCode,$Country&appid=$ApiToken&units=imperial"

    try {
        $response = Invoke-WebRequest -Uri $url -Method Get -UseBasicParsing -ErrorAction Stop

        if ($response.StatusCode -eq 200) {
            $json  = $response.Content | ConvertFrom-Json
            $epoch = [datetime]'1970-01-01T00:00:00Z'

            [PSCustomObject]@{
                City      = $json.name
                Sunrise   = $epoch.AddSeconds($json.sys.sunrise)
                Sunset    = $epoch.AddSeconds($json.sys.sunset)
                TempF     = $json.main.temp
                Condition = "$($json.weather[0].main) ($($json.weather[0].description))"
                WindSpeed = $json.wind.speed
            }
        }
        else {
            Write-Warning "Unexpected status code: $($response.StatusCode)"
            $null
        }
    }
    catch {
        Write-Warning "Weather lookup failed: $_"
        $null
    }
}

function Confirm-ValidUrl {
    <#
    .SYNOPSIS
        Validates one or more URLs against an RFC-compliant regular expression.
    .PARAMETER URL
        One or more URL strings to validate.
    .PARAMETER Strict
        When set, requires the protocol (https:// etc.) to be present.
    .EXAMPLE
        Confirm-ValidUrl 'https://example.com'        # returns $true
    .EXAMPLE
        Confirm-ValidUrl @('https://ok.com', 'not-a-url') -Strict
        # Returns a collection of PSCustomObjects with URL and Valid properties.
    #>
    [CmdletBinding()]
    [OutputType([bool], [PSCustomObject[]])]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string[]]$URL,

        [switch]$Strict
    )

    begin {
        $collected = [System.Collections.Generic.List[string]]::new()
    }
    process {
        $collected.AddRange([string[]]$URL)
    }
    end {
        $protocolPart = if ($Strict) { '(?:(?:https?|ftp):\/\/)' } else { '(?:(?:https?|ftp):\/\/)?' }

        $regex = (
            '^' + $protocolPart +
            '(?:\S+(?::\S*)?@)?' +
            '(?:' +
                '(?!(?:10|127)(?:\.\d{1,3}){3})' +
                '(?!(?:169\.254|192\.168)(?:\.\d{1,3}){2})' +
                '(?!172\.(?:1[6-9]|2\d|3[0-1])(?:\.\d{1,3}){2})' +
                '(?:[1-9]\d?|1\d\d|2[01]\d|22[0-3])' +
                '(?:\.(?:1?\d{1,2}|2[0-4]\d|25[0-5])){2}' +
                '(?:\.(?:[1-9]\d?|1\d\d|2[0-4]\d|25[0-4]))' +
            '|' +
                '(?:(?:[a-z0-9\u00a1-\uffff][a-z0-9\u00a1-\uffff_-]{0,62})?[a-z0-9\u00a1-\uffff]\.)+' +
                '(?:[a-z\u00a1-\uffff]{2,}\.?)' +
            ')' +
            '(?::\d{2,5})?' +
            '(?:[/?#]\S*)?' +
            '$'
        )
        $regexOpts = [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'

        if ($collected.Count -eq 1) {
            ([regex]::Match($collected[0], $regex, $regexOpts)).Success
        }
        else {
            foreach ($address in $collected) {
                [PSCustomObject]@{
                    URL   = $address
                    Valid = ([regex]::Match($address, $regex, $regexOpts)).Success
                }
            }
        }
    }
}

function Get-PublicIPAddress {
    <#
    .SYNOPSIS
        Returns the current machine's public-facing IP address.
    .EXAMPLE
        Get-PublicIPAddress
        # Returns: '203.0.113.45'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    try {
        (Invoke-WebRequest -Uri 'https://ifconfig.me/ip' -UseBasicParsing -ErrorAction Stop).Content.Trim()
    }
    catch {
        try {
            # Fallback mirror
            (Invoke-WebRequest -Uri 'https://api.ipify.org' -UseBasicParsing -ErrorAction Stop).Content.Trim()
        }
        catch {
            Write-Warning "Could not retrieve public IP address: $_"
            $null
        }
    }
}

function Get-RandomExcuse {
    <#
    .SYNOPSIS
        Generates a randomized, humorous excuse for missing an event.
    .EXAMPLE
        Get-RandomExcuse
        # "Sorry, I can't come — my ex just stole my bicycle."
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $intros = @(
        "Sorry, I can't come",
        "Please forgive my absence",
        "This is going to sound crazy, but",
        "I can't go because",
        "I feel terrible, but",
        "I regretfully cannot attend",
        "This is going to sound like an excuse, but",
        "I know you're going to hate me, but"
    )
    $scapegoats = @(
        'my nephew',
        'the Pope',
        'my ex',
        'a high school marching band',
        'a sad clown',
        'my Tinder date',
        'a professional cricket team',
        'Dan Rather',
        'the kid from Air Bud'
    )
    $delays = @(
        'just broke down.',
        'is having a nervous breakdown.',
        "won't stop telling knock-knock jokes.",
        'stole my bicycle.',
        'found my box of human teeth.',
        "won't stop calling me.",
        'poured lemonade in my gas tank.',
        'died in front of me.'
    )

    "$((Get-Random $intros)) $(Get-Random $scapegoats) $(Get-Random $delays)"
}

Export-ModuleMember -Function @(
    'Get-Weather',
    'Confirm-ValidUrl',
    'Get-PublicIPAddress',
    'Get-RandomExcuse'
)
