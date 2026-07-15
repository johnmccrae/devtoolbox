#Requires -Version 5.1
<#
.SYNOPSIS
    Developer tool functions: GitHub REST API helpers and parallel job processing.
.DESCRIPTION
    Connect-GitHub              - Initialises GitHub API headers from a PAT or $env:GITHUB_TOKEN.
    Get-GitHubRepository        - Returns metadata for a single GitHub repository.
    Get-GitHubRepositoryList    - Lists all repositories for a GitHub organisation.
    Get-GitHubFileCommitDate    - Returns the last commit date for a specific file in a repo.
    Invoke-ParallelJob          - Runs a scriptblock against a collection in parallel with progress.

NOTE: Invoke-ParallelJob uses ForEach-Object -Parallel which requires PowerShell 7+.
      All other functions work on PowerShell 5.1+.
#>

# Module-scoped connection state
$script:GitHubHeaders = $null
$script:GitHubOrg     = $null

function Connect-GitHub {
    <#
    .SYNOPSIS
        Stores GitHub API authentication headers for use by other DevTools functions.
    .PARAMETER AccessToken
        A GitHub Personal Access Token (PAT). Defaults to $env:GITHUB_TOKEN.
    .PARAMETER Organization
        Default GitHub organisation for subsequent calls.
    .EXAMPLE
        Connect-GitHub -AccessToken $myPat -Organization 'chef'
    .EXAMPLE
        $env:GITHUB_TOKEN = 'ghp_...'
        Connect-GitHub -Organization 'myorg'
    #>
    [CmdletBinding()]
    param(
        [string]$AccessToken = $env:GITHUB_TOKEN,
        [string]$Organization
    )

    if (-not $AccessToken) {
        throw "GitHub access token required. Set `$env:GITHUB_TOKEN or pass -AccessToken."
    }

    $script:GitHubHeaders = @{
        'Authorization'        = "Bearer $AccessToken"
        'Accept'               = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
    }

    if ($Organization) {
        $script:GitHubOrg = $Organization
    }

    Write-Verbose "GitHub connection initialised$(if ($Organization) { " for org: $Organization" })."
}

function Get-GitHubRepository {
    <#
    .SYNOPSIS
        Returns metadata for a single GitHub repository.
    .PARAMETER RepositoryName
        The repository name (without the owner prefix).
    .PARAMETER Owner
        The owner (user or org). Defaults to the organisation set in Connect-GitHub.
    .EXAMPLE
        Get-GitHubRepository -RepositoryName 'chef'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RepositoryName,

        [string]$Owner = $script:GitHubOrg
    )

    if (-not $script:GitHubHeaders) { throw "Not connected. Run Connect-GitHub first." }
    if (-not $Owner)                { throw "Owner required. Pass -Owner or run Connect-GitHub -Organization." }

    Invoke-RestMethod -Method Get `
        -Uri     "https://api.github.com/repos/$Owner/$RepositoryName" `
        -Headers $script:GitHubHeaders
}

function Get-GitHubRepositoryList {
    <#
    .SYNOPSIS
        Lists all repositories for a GitHub organisation.
    .PARAMETER Organization
        The GitHub organisation slug. Defaults to the one set in Connect-GitHub.
    .EXAMPLE
        Get-GitHubRepositoryList | Select-Object name, visibility, updated_at
    #>
    [CmdletBinding()]
    param(
        [string]$Organization = $script:GitHubOrg
    )

    if (-not $script:GitHubHeaders) { throw "Not connected. Run Connect-GitHub first." }
    if (-not $Organization)         { throw "Organization required." }

    Invoke-RestMethod -Method Get `
        -Uri     "https://api.github.com/orgs/$Organization/repos" `
        -Headers $script:GitHubHeaders
}

function Get-GitHubFileCommitDate {
    <#
    .SYNOPSIS
        Returns the most recent commit date for a specific file in a GitHub repository.
    .PARAMETER Owner
        Repository owner (user or org).
    .PARAMETER Repository
        Repository name.
    .PARAMETER FilePath
        Relative path to the file within the repository (e.g. 'src/main.ps1').
    .EXAMPLE
        Get-GitHubFileCommitDate -Owner 'chef' -Repository 'chef' -FilePath 'README.md'
    .OUTPUTS
        [datetime] of the last commit touching that file, or $null if no commits found.
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter(Mandatory)]
        [string]$Owner,

        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [string]$FilePath
    )

    if (-not $script:GitHubHeaders) { throw "Not connected. Run Connect-GitHub first." }

    $uri     = "https://api.github.com/repos/$Owner/$Repository/commits?path=$([uri]::EscapeDataString($FilePath))&page=1&per_page=1"
    $commits = Invoke-RestMethod -Method Get -Uri $uri -Headers $script:GitHubHeaders

    if ($commits -and $commits.Count -gt 0) {
        [datetime]$commits[0].commit.committer.date
    }
    else {
        Write-Warning "No commits found for '$FilePath' in $Owner/$Repository."
        $null
    }
}

function Invoke-ParallelJob {
    <#
    .SYNOPSIS
        Runs a scriptblock against each item in a collection using parallel threads, with live progress.
    .DESCRIPTION
        Requires PowerShell 7+ (uses ForEach-Object -Parallel).
        Uses a synchronized hashtable for thread-safe progress tracking.
    .PARAMETER InputObject
        The objects to process. Accepts pipeline input.
    .PARAMETER ScriptBlock
        The scriptblock to run for each item. The item is available as $_.
    .PARAMETER ThrottleLimit
        Maximum number of parallel threads. Default: 5.
    .EXAMPLE
        1..20 | Invoke-ParallelJob -ScriptBlock { Start-Sleep -Milliseconds (Get-Random -Max 500); $_ * 2 }
    .EXAMPLE
        $servers | Invoke-ParallelJob -ScriptBlock { Test-Connection $_ -Count 1 } -ThrottleLimit 10
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [object[]]$InputObject,

        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [ValidateRange(1, 128)]
        [int]$ThrottleLimit = 5
    )

    begin {
        if ($PSVersionTable.PSVersion.Major -lt 7) {
            throw "Invoke-ParallelJob requires PowerShell 7 or later."
        }
        $collection = [System.Collections.Generic.List[object]]::new()
    }
    process {
        $collection.AddRange([object[]]$InputObject)
    }
    end {
        $syncHash = [hashtable]::Synchronized(@{
            Completed = 0
            Output    = [System.Collections.Generic.List[object]]::new()
        })

        $jobs = $collection | ForEach-Object -ThrottleLimit $ThrottleLimit -AsJob -Parallel {
            $sh = $using:syncHash
            $sb = $using:ScriptBlock

            $result = & $sb $_
            $sh.Output.Add($result)
            [System.Threading.Interlocked]::Increment([ref]$sh.Completed) | Out-Null
        }

        $total = $collection.Count
        while ($jobs.State -eq 'Running') {
            Start-Sleep -Milliseconds 500
            $pct = if ($total -gt 0) { [int](($syncHash.Completed / $total) * 100) } else { 0 }
            Write-Progress -Activity 'Invoke-ParallelJob' `
                           -Status   "$($syncHash.Completed) of $total complete" `
                           -PercentComplete $pct
            Remove-Job -State Completed -ErrorAction SilentlyContinue
            [System.GC]::Collect()
        }

        Write-Progress -Activity 'Invoke-ParallelJob' -Completed
        $jobs | Receive-Job -Wait -AutoRemoveJob -ErrorAction SilentlyContinue | Out-Null

        $syncHash.Output
    }
}

Export-ModuleMember -Function @(
    'Connect-GitHub',
    'Get-GitHubRepository',
    'Get-GitHubRepositoryList',
    'Get-GitHubFileCommitDate',
    'Invoke-ParallelJob'
)
